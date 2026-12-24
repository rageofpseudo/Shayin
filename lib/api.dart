import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

/// Tous les appels au serveur Shayin passent par ici.
class ShayinApi {
  ShayinApi({
    this.baseUrl = 'https://backend-shayin.onrender.com',
    http.Client? client,
    this.retryDelay = const Duration(seconds: 2),
  }) : client = client ?? http.Client();

  final String baseUrl;
  final http.Client client;
  final Duration retryDelay;

  /// Render endort le serveur gratuit : le premier appel peut être très long.
  static const _timeout = Duration(seconds: 60);

  Uri _uri(String path, [Map<String, String>? query]) =>
      Uri.parse('$baseUrl$path').replace(queryParameters: query);

  Future<dynamic> _get(Uri uri) async {
    for (var attempt = 1; ; attempt++) {
      final res = await client.get(uri).timeout(_timeout);
      if (res.statusCode == 200) return jsonDecode(utf8.decode(res.bodyBytes));
      if (res.statusCode < 500 || attempt == 3) {
        throw http.ClientException('HTTP ${res.statusCode}', uri);
      }
      await Future.delayed(retryDelay);
    }
  }

  Future<List<Song>> _songs(Uri uri) async => [
    for (final s in await _get(uri) as List)
      Song.fromJson(s as Map<String, dynamic>),
  ];

  Future<List<Song>> search(String query) =>
      _songs(_uri('/searchQQ', {'q': query}));
  Future<List<Song>> favorites() => _songs(_uri('/favorites'));
  Future<List<Song>> history() => _songs(_uri('/history'));

  Future<List<Map<String, dynamic>>> lyrics(Song song) async {
    final data = await _get(
      _uri('/lyricsQQ', {
        'songmid': song.songmid!,
        'title': song.title,
        'artist': song.artist,
        'album_pic': song.albumPic,
      }),
    );
    return [
      for (final l in (data['lyrics_lines'] as List? ?? []))
        l as Map<String, dynamic>,
    ];
  }

  /// Envoie l'extrait audio. Renvoie `null` si le morceau n'est pas reconnu.
  Future<Map<String, dynamic>?> recognize(String filePath) async {
    final request = http.MultipartRequest('POST', _uri('/recognize'))
      ..files.add(await http.MultipartFile.fromPath('file', filePath));
    final res = await http.Response.fromStream(
      await client.send(request).timeout(_timeout),
    );
    if (res.statusCode != 200) {
      throw http.ClientException('HTTP ${res.statusCode}');
    }
    final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    return data['found'] == true ? data : null;
  }

  Future<bool> isFavorite(String songmid) async =>
      (await _get(_uri('/favorites/check/$songmid')))['is_favorite'] == true;

  Future<void> addFavorite(Song s) => _send(
    client.post(
      _uri('/favorites'),
      headers: _json,
      body: jsonEncode(_songBody(s)),
    ),
  );

  Future<void> removeFavorite(String songmid) =>
      _send(client.delete(_uri('/favorites/$songmid')));

  Future<void> addHistory(Song s) => _send(
    client.post(
      _uri('/history'),
      headers: _json,
      body: jsonEncode({
        ..._songBody(s),
        'viewed_at': DateTime.now().toIso8601String(),
      }),
    ),
  );

  Future<void> clearHistory() => _send(client.delete(_uri('/history')));

  static const _json = {'Content-Type': 'application/json'};

  Map<String, dynamic> _songBody(Song s) => {
    'songmid': s.songmid,
    'title': s.title,
    'artist': s.artist,
    'album_pic': s.albumPic,
  };

  Future<void> _send(Future<http.Response> request) async {
    final res = await request.timeout(_timeout);
    if (res.statusCode >= 300) {
      throw http.ClientException('HTTP ${res.statusCode}');
    }
  }
}
