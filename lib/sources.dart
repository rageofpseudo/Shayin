import 'dart:convert';

import 'package:http/http.dart' as http;

import 'lrc.dart';
import 'matching.dart';
import 'models.dart';
import 'romanize.dart';

/// Ce qu'une source renvoie, avant calcul du pinyin/romaji.
class RawLyrics {
  const RawLyrics(
    this.source, {
    this.synced = const {},
    this.plain = const [],
    this.romaji = const {},
    this.translation = const {},
    this.match = Match.full,
  });

  final String source;
  final Map<Duration, String> synced;
  final List<String> plain;

  /// Romaji et traduction chinoise, alignés sur les horodatages de [synced].
  final Map<Duration, String> romaji;
  final Map<Duration, String> translation;
  final Match match;

  bool get isEmpty => synced.isEmpty && plain.isEmpty;

  /// Plus c'est haut, meilleur c'est : d'abord la bonne chanson, puis le
  /// romaji écrit par des humains, puis la synchronisation.
  int get score =>
      (match == Match.full || romaji.isNotEmpty ? 4 : 0) +
      (synced.isNotEmpty ? 2 : 0) +
      (romaji.isNotEmpty ? 1 : 0);

  Lyrics toLyrics() {
    final language = detectLanguage(synced.isEmpty ? plain : synced.values);
    LyricLine line(String text, [Duration? time]) => LyricLine(
      time: time,
      text: text,
      reading:
          (language == LyricsLanguage.japanese ? romaji[time] : null) ??
          readingFor(text, language),
      translation: translation[time] ?? '',
    );
    return Lyrics(
      language: language,
      source: source,
      uncertain: match != Match.full,
      lines: synced.isEmpty
          ? [for (final t in plain) line(t)]
          : [for (final e in synced.entries) line(e.value, e.key)],
    );
  }
}

/// NetEase, QQ Music et LRCLIB, appelés directement depuis le téléphone, sans
/// clé. Les deux premiers sont des API non officielles : elles peuvent changer,
/// d'où trois sources indépendantes.
class MusicSources {
  MusicSources([http.Client? client]) : client = client ?? http.Client();

  final http.Client client;
  static const _timeout = Duration(seconds: 10);

  Future<dynamic> _get(Uri uri, [String? referer]) async {
    final res = await client
        .get(uri, headers: {'User-Agent': 'Shayin/1.0', 'Referer': ?referer})
        .timeout(_timeout);
    if (res.statusCode != 200) {
      throw http.ClientException('HTTP ${res.statusCode}', uri);
    }
    return jsonDecode(utf8.decode(res.bodyBytes));
  }

  Future<dynamic> _netease(String path, Map<String, String> query) =>
      _get(Uri.https('music.163.com', path, query), 'https://music.163.com');

  Future<dynamic> _qq(String path, Map<String, String> query) =>
      _get(Uri.https('c.y.qq.com', path, query), 'https://y.qq.com/');

  Future<List<Song>> searchNetease(String query) async {
    final data = await _netease('/api/cloudsearch/pc', {
      's': query,
      'type': '1',
      'limit': '15',
    });
    return [
      for (final s in data['result']?['songs'] as List? ?? [])
        Song(
          title: '${s['name']}',
          artist: (s['ar'] as List? ?? []).map((a) => a['name']).join(' / '),
          albumPic: '${s['al']?['picUrl'] ?? ''}'.replaceFirst(
            'http://',
            'https://',
          ),
          neteaseId: '${s['id']}',
        ),
    ];
  }

  /// La suggestion QQ est courte mais c'est elle qui a les artistes absents de
  /// NetEase (周杰伦, par exemple).
  Future<List<Song>> searchQQ(String query) async {
    final data = await _qq('/splcloud/fcgi-bin/smartbox_new.fcg', {
      'key': query,
      'format': 'json',
    });
    return [
      for (final s in data['data']?['song']?['itemlist'] as List? ?? [])
        Song(
          title: '${s['name']}',
          artist: '${s['singer']}',
          qqMid: '${s['mid']}',
        ),
    ];
  }

  /// Recherche affichée à l'utilisateur : NetEase et QQ fusionnés.
  Future<List<Song>> search(String query) async {
    Object? error;
    Future<List<Song>> safe(Future<List<Song>> f) => f.catchError((Object e) {
      error = e;
      return <Song>[];
    });
    final results = await Future.wait([
      safe(searchQQ(query)),
      safe(searchNetease(query)),
    ]);
    final songs = <String, Song>{};
    for (final s in results.expand((r) => r)) {
      // Même chanson chez les deux : on garde les deux identifiants et la
      // pochette, que QQ ne donne pas.
      final other = songs[s.key];
      songs[s.key] = other == null ? s : other.merge(s);
    }
    if (songs.isEmpty && error != null) throw error!;
    return songs.values.toList();
  }

  Future<RawLyrics?> _fromNetease(Song song) async {
    var id = song.neteaseId;
    var match = Match.full;
    if (id == null) {
      final best = _best(
        await searchNetease('${song.title} ${song.artist}'),
        song,
      );
      if (best == null) return null;
      id = best.item.neteaseId!;
      match = best.match;
    }
    final data = await _netease('/api/song/lyric', {
      'id': id,
      'lv': '-1',
      'tv': '-1',
      'rv': '-1',
    });
    return RawLyrics(
      'NetEase',
      match: match,
      synced: parseLrc(data['lrc']?['lyric'] as String?),
      romaji: parseLrc(data['romalrc']?['lyric'] as String?),
      translation: parseLrc(data['tlyric']?['lyric'] as String?),
    );
  }

  Future<RawLyrics?> _fromQQ(Song song) async {
    var mid = song.qqMid;
    var match = Match.full;
    if (mid == null) {
      final best =
          _best(await searchQQ('${song.title} ${song.artist}'), song) ??
          _best(await searchQQ(song.title), song);
      if (best == null) return null;
      mid = best.item.qqMid!;
      match = best.match;
    }
    final data = await _qq('/lyric/fcgi-bin/fcg_query_lyric_new.fcg', {
      'songmid': mid,
      'format': 'json',
      'nobase64': '1',
    });
    Map<Duration, String> read(Object? lrc) =>
        parseLrc(_unescape('${lrc ?? ''}'))
          ..removeWhere((_, text) => text == '//');
    return RawLyrics(
      'QQ Music',
      match: match,
      synced: read(data['lyric']),
      translation: read(data['trans']),
    );
  }

  Future<RawLyrics?> _fromLrclib(Song song) async {
    final results = await _get(
      Uri.https('lrclib.net', '/api/search', {'track_name': song.title}),
    );
    final best = bestMatch<dynamic>(
      (results as List).where(
        (r) => r['syncedLyrics'] != null || r['plainLyrics'] != null,
      ),
      title: song.title,
      artist: song.artist,
      titleOf: (r) => '${r['trackName']}',
      artistOf: (r) => '${r['artistName']}',
    );
    if (best == null) return null;
    return RawLyrics(
      'LRCLIB',
      match: best.match,
      synced: parseLrc(best.item['syncedLyrics'] as String?),
      plain: '${best.item['plainLyrics'] ?? ''}'
          .split('\n')
          .where((l) => l.trim().isNotEmpty)
          .toList(),
    );
  }

  ({Song item, Match match})? _best(List<Song> songs, Song wanted) =>
      bestMatch<Song>(
        songs,
        title: wanted.title,
        artist: wanted.artist,
        titleOf: (s) => s.title,
        artistOf: (s) => s.artist,
      );

  /// Essaie les sources dans l'ordre et s'arrête dès qu'une réponse est sûre.
  /// Renvoie `null` si aucune n'a les paroles ; lève une erreur si on n'a rien
  /// trouvé *et* qu'une source était injoignable.
  Future<Lyrics?> lyrics(Song song) async {
    final order = [_fromNetease, _fromQQ, _fromLrclib];
    // Choisie dans la recherche QQ : on commence par QQ.
    if (song.qqMid != null) order.insert(0, order.removeAt(1));

    RawLyrics? best;
    Object? error;
    for (final source in order) {
      try {
        final found = await source(song);
        if (found == null || found.isEmpty) continue;
        if (best == null || found.score > best.score) best = found;
        if (found.romaji.isNotEmpty) break;
        // En japonais, une réponse sûre sans romaji ne suffit pas : on
        // continue à chercher une source qui en a.
        if (found.match == Match.full &&
            found.synced.isNotEmpty &&
            detectLanguage(found.synced.values) != LyricsLanguage.japanese) {
          break;
        }
      } catch (e) {
        error = e;
      }
    }
    if (best == null && error != null) throw error;
    return best?.toLyrics();
  }
}

String _unescape(String s) => s
    .replaceAll('&apos;', "'")
    .replaceAll('&#39;', "'")
    .replaceAll('&quot;', '"')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&amp;', '&');
