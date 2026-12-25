import 'package:kana_kit/kana_kit.dart';
import 'package:lpinyin/lpinyin.dart';

import 'models.dart';

const _kanaKit = KanaKit();
final _kana = RegExp(r'[\u3041-\u309F\u30A1-\u30FF]');
final _han = RegExp(r'[\u3400-\u9FFF]');
final _japaneseRun = RegExp(r'[\u3041-\u309F\u30A1-\u30FA\u30FC]+');

/// Le japonais mélange kanji et kana, le chinois n'a jamais de kana. On décide
/// donc sur l'ensemble des paroles : un seul mot japonais dans une chanson
/// chinoise ne doit pas la faire basculer.
LyricsLanguage detectLanguage(Iterable<String> lines) {
  var kana = 0, han = 0;
  for (final line in lines) {
    if (_kana.hasMatch(line)) {
      kana++;
    } else if (_han.hasMatch(line)) {
      han++;
    }
  }
  if (kana == 0 && han == 0) return LyricsLanguage.other;
  return kana * 5 >= kana + han
      ? LyricsLanguage.japanese
      : LyricsLanguage.chinese;
}

/// Pinyin avec tons, calculé sur le téléphone.
String toPinyin(String text) {
  if (!_han.hasMatch(text)) return '';
  try {
    return PinyinHelper.getPinyinE(
      text,
      separator: ' ',
      format: PinyinFormat.WITH_TONE_MARK,
    ).replaceAll(RegExp(r'\s+'), ' ').trim();
  } catch (_) {
    return '';
  }
}

/// Romaji des kana uniquement. La lecture d'un kanji dépend du contexte et
/// demanderait un dictionnaire japonais : on le laisse tel quel plutôt que
/// d'inventer. Les particules は/へ restent « ha »/« he » pour la même raison.
String kanaToRomaji(String text) {
  if (!_kana.hasMatch(text)) return '';
  final out = text.replaceAllMapped(_japaneseRun, (m) {
    var romaji = _kanaKit.toRomaji(m[0]!);
    // « ラーメン » : kana_kit rend le ー par un tiret, on répète la voyelle.
    romaji = romaji.replaceAllMapped(
      RegExp(r'([aeiou])-+'),
      (v) => v[1]! * v[0]!.length,
    );
    return ' $romaji ';
  });
  return out.replaceAll(RegExp(r'\s+'), ' ').trim();
}

String readingFor(String text, LyricsLanguage language) => switch (language) {
  LyricsLanguage.chinese => toPinyin(text),
  LyricsLanguage.japanese => kanaToRomaji(text),
  LyricsLanguage.other => '',
};

bool hasUnreadKanji(String reading) => _han.hasMatch(reading);

bool hasChineseOrJapanese(String text) =>
    _han.hasMatch(text) || _kana.hasMatch(text);
