import 'dart:convert';

import 'api.dart';
import 'lrc.dart';
import 'matching.dart';
import 'models.dart';
import 'romanize.dart';

/// Paroles synchronisées trouvées hors de notre serveur.
class SyncedLyrics {
  const SyncedLyrics(this.source, this.match, this.lines, this.romaji);
  final String source;
  final Match match;
  final Map<Duration, String> lines;

  /// Romaji écrit par des humains (NetEase), aligné sur les mêmes horodatages.
  final Map<Duration, String> romaji;
}

/// Combine trois sources :
///  * NetEase : synchronisé + vrai romaji pour beaucoup de chansons japonaises ;
///  * LRCLIB : synchronisé, en secours ;
///  * notre serveur (QQ) : traductions, et secours si rien de synchronisé.
class LyricsRepository {
  LyricsRepository(this.api);

  final ShayinApi api;
  static const _timeout = Duration(seconds: 8);
  static const _headers = {
    'User-Agent': 'Shayin/1.0',
    'Referer': 'https://music.163.com',
  };

  /// Émet d'abord les paroles synchronisées (rapides), puis une version
  /// complétée des traductions quand le serveur a répondu (parfois lent).
  Stream<Lyrics> load(Song song) async* {
    Object? serverError;
    final server = song.songmid == null
        ? Future.value(<Map<String, dynamic>>[])
        : api.lyrics(song).catchError((Object e) {
            serverError = e;
            return <Map<String, dynamic>>[];
          });

    var synced = await _safe(_netease(song));
    // Artiste non confirmé sur NetEase : LRCLIB a peut-être le bon.
    // Sauf s'il a du romaji : LRCLIB n'en a jamais.
    if (synced?.match != Match.full && (synced?.romaji.isEmpty ?? true)) {
      final other = await _safe(_lrclib(song));
      if (other != null && (synced == null || other.match == Match.full)) {
        synced = other;
      }
    }
    if (synced != null) yield combine(synced, const []);

    final lines = await server;
    if (synced != null) {
      if (lines.isNotEmpty) yield combine(synced, lines);
    } else if (lines.isNotEmpty) {
      yield fromServer(lines);
    } else if (serverError != null) {
      throw serverError!;
    }
  }

  static Lyrics combine(
    SyncedLyrics synced,
    List<Map<String, dynamic>> server,
  ) {
    final language = detectLanguage(synced.lines.values);
    final translations = {
      for (final l in server)
        normalize('${l['hanzi'] ?? ''}'): '${l['translation'] ?? ''}',
    }..remove('');
    return Lyrics(
      language: language,
      source: synced.source,
      uncertain: synced.match != Match.full,
      lines: [
        for (final e in synced.lines.entries)
          LyricLine(
            time: e.key,
            text: e.value,
            reading:
                (language == LyricsLanguage.japanese
                    ? synced.romaji[e.key]
                    : null) ??
                readingFor(e.value, language),
            translation: translations[normalize(e.value)] ?? '',
          ),
      ],
    );
  }

  static Lyrics fromServer(List<Map<String, dynamic>> server) {
    final language = detectLanguage(server.map((l) => '${l['hanzi'] ?? ''}'));
    return Lyrics(
      language: language,
      source: 'QQ Music',
      lines: [
        for (final l in server)
          () {
            final text = '${l['hanzi'] ?? ''}';
            // Le « pinyin » du serveur sur des kanji japonais serait une
            // lecture chinoise : on ne le garde que pour le chinois.
            final pinyin = '${l['pinyin'] ?? ''}';
            return LyricLine(
              text: text,
              reading: language == LyricsLanguage.chinese && pinyin.isNotEmpty
                  ? pinyin
                  : readingFor(text, language),
              translation: '${l['translation'] ?? ''}',
            );
          }(),
      ],
    );
  }

  /// Une source externe qui échoue ne doit jamais bloquer les autres.
  Future<T?> _safe<T>(Future<T?> future) async {
    try {
      return await future;
    } catch (_) {
      return null;
    }
  }

  Future<dynamic> _getJson(Uri uri) async {
    final res = await api.client.get(uri, headers: _headers).timeout(_timeout);
    if (res.statusCode != 200) return null;
    return jsonDecode(utf8.decode(res.bodyBytes));
  }

  Future<SyncedLyrics?> _netease(Song song) async {
    final search = await _getJson(
      Uri.https('music.163.com', '/api/search/get', {
        's': '${song.title} ${song.artist}',
        'type': '1',
        'limit': '10',
      }),
    );
    final best = bestMatch<dynamic>(
      search?['result']?['songs'] as List? ?? [],
      title: song.title,
      artist: song.artist,
      titleOf: (s) => '${s['name']}',
      artistOf: (s) =>
          (s['artists'] as List? ?? []).map((a) => a['name']).join(' '),
    );
    if (best == null) return null;

    final data = await _getJson(
      Uri.https('music.163.com', '/api/song/lyric', {
        'id': '${best.item['id']}',
        'lv': '-1',
        'tv': '-1',
        'rv': '-1',
      }),
    );
    final lines = parseLrc(data?['lrc']?['lyric'] as String?);
    if (lines.isEmpty) return null;
    return SyncedLyrics(
      'NetEase',
      best.match,
      lines,
      parseLrc(data?['romalrc']?['lyric'] as String?),
    );
  }

  Future<SyncedLyrics?> _lrclib(Song song) async {
    final results = await _getJson(
      Uri.https('lrclib.net', '/api/search', {'track_name': song.title}),
    );
    final best = bestMatch<dynamic>(
      (results as List? ?? []).where((r) => r['syncedLyrics'] != null),
      title: song.title,
      artist: song.artist,
      titleOf: (r) => '${r['trackName']}',
      artistOf: (r) => '${r['artistName']}',
    );
    if (best == null) return null;
    final lines = parseLrc(best.item['syncedLyrics'] as String?);
    if (lines.isEmpty) return null;
    return SyncedLyrics('LRCLIB', best.match, lines, const {});
  }
}
