import 'matching.dart';

/// Une chanson telle que l'app la manipule, quelle que soit sa provenance.
class Song {
  const Song({
    required this.title,
    required this.artist,
    this.albumPic = '',
    this.neteaseId,
    this.qqMid,
    this.startOffset,
    this.recognizedAt,
  });

  final String title;
  final String artist;
  final String albumPic;

  /// Identifiants chez les sources, quand la chanson vient de la recherche :
  /// les paroles sont alors prises directement, sans deviner.
  final String? neteaseId;
  final String? qqMid;

  /// Position dans le morceau à l'instant [recognizedAt], pour caler le
  /// karaoké tout seul après une reconnaissance.
  final Duration? startOffset;
  final DateTime? recognizedAt;

  Song merge(Song other) => Song(
    title: title,
    artist: artist,
    albumPic: albumPic.isEmpty ? other.albumPic : albumPic,
    neteaseId: neteaseId ?? other.neteaseId,
    qqMid: qqMid ?? other.qqMid,
  );

  /// Identité d'une chanson pour les favoris et l'historique.
  String get key {
    String part(String v) => normalize(v).isEmpty ? v : normalize(v);
    return '${part(title)}|${part(artist)}';
  }

  Map<String, dynamic> toJson() => {
    'title': title,
    'artist': artist,
    'albumPic': albumPic,
    'neteaseId': neteaseId,
    'qqMid': qqMid,
  };

  factory Song.fromJson(Map<String, dynamic> json) => Song(
    title: json['title'] as String,
    artist: json['artist'] as String,
    albumPic: json['albumPic'] as String? ?? '',
    neteaseId: json['neteaseId'] as String?,
    qqMid: json['qqMid'] as String?,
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
