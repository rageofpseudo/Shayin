/// Une chanson telle que l'app la manipule, quelle que soit sa provenance.
class Song {
  const Song({
    required this.title,
    required this.artist,
    this.songmid,
    this.albumPic = '',
    this.startOffset,
    this.recognizedAt,
  });

  final String title;
  final String artist;

  /// Identifiant QQ Music. `null` si QQ n'a pas le morceau : dans ce cas pas de
  /// favori possible, mais les paroles peuvent venir des autres sources.
  final String? songmid;
  final String albumPic;

  /// Position dans le morceau au début de l'enregistrement, si le serveur la
  /// renvoie (`play_offset_ms`). Sert à caler le karaoké tout seul.
  final Duration? startOffset;
  final DateTime? recognizedAt;

  /// Lit une entrée de `/searchQQ` (`id`), `/favorites` ou `/history` (`songmid`).
  factory Song.fromJson(Map<String, dynamic> json) => Song(
    title: (json['title'] ?? 'Unknown').toString(),
    artist: (json['artist'] ?? 'Unknown').toString(),
    songmid: (json['songmid'] ?? json['id'])?.toString(),
    albumPic: (json['album_pic'] ?? '').toString(),
  );
}

class LyricLine {
  const LyricLine({
    required this.text,
    this.reading = '',
    this.translation = '',
    this.time,
  });

  /// Texte original (hanzi, kanji/kana...).
  final String text;

  /// Pinyin ou romaji.
  final String reading;
  final String translation;

  /// Horodatage dans le morceau, `null` si les paroles ne sont pas synchronisées.
  final Duration? time;
}

enum LyricsLanguage { chinese, japanese, other }

class Lyrics {
  const Lyrics({
    required this.lines,
    required this.language,
    required this.source,
    this.uncertain = false,
  });

  final List<LyricLine> lines;
  final LyricsLanguage language;
  final String source;

  /// Vrai quand le titre correspond mais pas le nom d'artiste (ex. « Kenshi
  /// Yonezu » contre « 米津玄師 ») : on affiche, mais on prévient.
  final bool uncertain;

  bool get isSynced => lines.any((l) => l.time != null);
}
