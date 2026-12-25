/// Lecture du format LRC : `[mm:ss.xx] texte`.
final _tag = RegExp(r'\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]');

/// Lignes de crédits placées au début (« 作词 : ... », « 鼓：... »). Les rôles
/// sont trop variés pour être listés : tout court libellé suivi de « : » dans
/// les premières secondes en est un, sauf les indications de chanteur.
final _credit = RegExp(r'^(?!\s*[男女合]\s*[:：])[^:：]{1,12}[:：]');
const _intro = Duration(seconds: 40);

Map<Duration, String> parseLrc(String? lrc) {
  final lines = <Duration, String>{};
  if (lrc == null) return lines;
  for (final raw in lrc.split('\n')) {
    final tags = _tag.allMatches(raw).toList();
    if (tags.isEmpty) continue;
    final text = raw.substring(tags.last.end).trim();
    if (text.isEmpty) continue;
    for (final m in tags) {
      final time = Duration(
        minutes: int.parse(m[1]!),
        seconds: int.parse(m[2]!),
        milliseconds: int.parse((m[3] ?? '0').padRight(3, '0')),
      );
      if (time < _intro && _credit.hasMatch(text)) continue;
      lines[time] = text;
    }
  }
  return Map.fromEntries(
    lines.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
  );
}
