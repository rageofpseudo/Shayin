/// Lecture du format LRC : `[mm:ss.xx] texte`.
final _tag = RegExp(r'\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]');

/// Lignes de crédits que NetEase place au début (« 作词 : ... »).
final _credit = RegExp(
  r'^\s*(作词|作詞|作曲|编曲|編曲|制作人|製作人|混音|母带|和声|吉他|贝斯|词|曲)\s*[:：]',
);

Map<Duration, String> parseLrc(String? lrc) {
  final lines = <Duration, String>{};
  if (lrc == null) return lines;
  for (final raw in lrc.split('\n')) {
    final tags = _tag.allMatches(raw).toList();
    if (tags.isEmpty) continue;
    final text = raw.substring(tags.last.end).trim();
    if (text.isEmpty || _credit.hasMatch(text)) continue;
    for (final m in tags) {
      lines[Duration(
            minutes: int.parse(m[1]!),
            seconds: int.parse(m[2]!),
            milliseconds: int.parse((m[3] ?? '0').padRight(3, '0')),
          )] =
          text;
    }
  }
  return Map.fromEntries(
    lines.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
  );
}
