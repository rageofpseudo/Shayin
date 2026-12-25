import 'package:lpinyin/lpinyin.dart';

/// Comparaison de titres/artistes entre ACRCloud, QQ, NetEase et LRCLIB, qui
/// n'écrivent jamais un même morceau exactement pareil.
String normalize(String value) {
  var s = value
      .toLowerCase()
      .replaceAll(RegExp(r'[\(（\[【《][^\)）\]】》]*[\)）\]】》]'), '')
      .replaceAll(RegExp(r'\b(feat|ft)\.?\s.*$'), '');
  // Traditionnel et simplifié doivent se valoir (愛 / 爱).
  s = ChineseHelper.convertToSimplifiedChinese(s);
  return s.replaceAll(
    RegExp(r'[^0-9a-z\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af]'),
    '',
  );
}

enum Match { none, titleOnly, full }

final _cjk = RegExp(r'[\u3040-\u30ff\u3400-\u9fff]');

Match matchSong({
  required String wantedTitle,
  required String wantedArtist,
  required String title,
  required String artist,
}) {
  final t = normalize(wantedTitle);
  if (t.isEmpty || t != normalize(title)) return Match.none;

  final a = normalize(wantedArtist), b = normalize(artist);
  if (a.isEmpty || a == 'unknown' || b.isEmpty) return Match.titleOnly;
  if (a.contains(b) || b.contains(a)) return Match.full;
  // Nom latin d'un côté, CJK de l'autre : impossible de comparer. Deux noms
  // dans la même écriture et différents = un autre morceau (beaucoup de titres
  // comme « Lemon » sont partagés).
  return _cjk.hasMatch(a) == _cjk.hasMatch(b) ? Match.none : Match.titleOnly;
}

/// Le meilleur candidat, ou `null` si aucun ne correspond.
({T item, Match match})? bestMatch<T>(
  Iterable<T> candidates, {
  required String title,
  required String artist,
  required String Function(T) titleOf,
  required String Function(T) artistOf,
}) {
  ({T item, Match match})? best;
  for (final c in candidates) {
    final m = matchSong(
      wantedTitle: title,
      wantedArtist: artist,
      title: titleOf(c),
      artist: artistOf(c),
    );
    if (m.index > (best?.match.index ?? 0)) best = (item: c, match: m);
  }
  return best;
}
