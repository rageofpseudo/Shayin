import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

/// Clés d'un projet « Audio & Video Recognition » sur console.acrcloud.com.
class AcrCredentials {
  const AcrCredentials({
    required this.host,
    required this.accessKey,
    required this.secret,
  });

  final String host;
  final String accessKey;
  final String secret;
}

/// Les clés sont saisies dans l'app et gardées chiffrées sur le téléphone :
/// elles ne sont ni dans le code ni dans l'APK.
class CredentialsStore {
  static const _storage = FlutterSecureStorage();

  Future<AcrCredentials?> read() async {
    try {
      final values = await _storage.readAll();
      final host = values['acr_host'],
          key = values['acr_key'],
          secret = values['acr_secret'];
      if (host == null || key == null || secret == null) return null;
      return AcrCredentials(host: host, accessKey: key, secret: secret);
    } catch (_) {
      return null; // stockage illisible (restauration de sauvegarde)
    }
  }

  Future<void> save(AcrCredentials c) async {
    await _storage.write(key: 'acr_host', value: c.host);
    await _storage.write(key: 'acr_key', value: c.accessKey);
    await _storage.write(key: 'acr_secret', value: c.secret);
  }
}

class Recognized {
  const Recognized(this.title, this.artist, {this.atStart, this.atEnd});

  final String title;
  final String artist;

  /// Position du morceau au début, ou à la fin, de l'extrait envoyé.
  final Duration? atStart;
  final Duration? atEnd;
}

class AcrError implements Exception {
  const AcrError(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Protocole d'identification ACRCloud (signature HMAC-SHA1, comme leur SDK).
class AcrCloud {
  AcrCloud([http.Client? client]) : client = client ?? http.Client();

  final http.Client client;

  static String sign(AcrCredentials c, String timestamp) {
    final text = 'POST\n/v1/identify\n${c.accessKey}\naudio\n1\n$timestamp';
    return base64Encode(
      Hmac(sha1, utf8.encode(c.secret)).convert(utf8.encode(text)).bytes,
    );
  }

  /// `null` si le morceau n'est pas reconnu.
  Future<Recognized?> identify(List<int> audio, AcrCredentials c) async {
    final timestamp = '${DateTime.now().millisecondsSinceEpoch ~/ 1000}';
    final request =
        http.MultipartRequest('POST', Uri.https(c.host, '/v1/identify'))
          ..fields.addAll({
            'access_key': c.accessKey,
            'data_type': 'audio',
            'signature_version': '1',
            'signature': sign(c, timestamp),
            'timestamp': timestamp,
            'sample_bytes': '${audio.length}',
          })
          ..files.add(
            http.MultipartFile.fromBytes(
              'sample',
              audio,
              filename: 'snippet.aac',
            ),
          );
    final res = await http.Response.fromStream(
      await client.send(request).timeout(const Duration(seconds: 20)),
    );
    return parse(utf8.decode(res.bodyBytes));
  }

  static Recognized? parse(String body) {
    final data = jsonDecode(body);
    final code = data['status']?['code'];
    if (code == 1001) return null;
    if (code != 0) {
      throw AcrError(switch (code) {
        3001 || 3014 => 'ACRCloud refused your keys. Check them in Settings.',
        3003 || 3015 => 'ACRCloud limit reached. Try again later.',
        _ => 'ACRCloud: ${data['status']?['msg'] ?? 'unknown error'}',
      });
    }
    final music = data['metadata']?['music'] as List?;
    if (music == null || music.isEmpty) return null;
    final m = music.first;
    Duration? ms(num? v) =>
        v == null ? null : Duration(milliseconds: v.toInt());
    final db = m['db_begin_time_offset_ms'] as num?;
    final sample = m['sample_begin_time_offset_ms'] as num?;
    return Recognized(
      '${m['title']}',
      (m['artists'] as List? ?? []).map((a) => a['name']).join(' / '),
      atStart: db != null && sample != null ? ms(db - sample) : null,
      atEnd: ms(m['play_offset_ms'] as num?),
    );
  }
}
