import 'package:google_mlkit_translation/google_mlkit_translation.dart';

import 'models.dart';
import 'romanize.dart';

/// Langues proposées pour la traduction faite sur le téléphone.
enum TranslationTarget {
  french('fr', 'Français', TranslateLanguage.french),
  english('en', 'English', TranslateLanguage.english);

  const TranslationTarget(this.code, this.label, this.language);

  final String code;
  final String label;
  final TranslateLanguage language;

  static TranslationTarget? fromCode(String? code) =>
      values.where((t) => t.code == code).firstOrNull;
}

/// Traduction par ML Kit, entièrement sur le téléphone : ni serveur ni clé.
/// Le modèle de chaque langue (environ 30 Mo) est téléchargé une seule fois.
class Translator {
  /// Lignes déjà traduites : refrains, ou retour sur la même chanson.
  final _cache = <(LyricsLanguage, TranslationTarget, String), String>{};

  static TranslateLanguage _source(LyricsLanguage language) =>
      language == LyricsLanguage.japanese
      ? TranslateLanguage.japanese
      : TranslateLanguage.chinese;

  /// Télécharge les modèles manquants ; [onDownload] prévient avant.
  Future<void> prepare(
    LyricsLanguage from,
    TranslationTarget to, {
    void Function()? onDownload,
  }) async {
    final models = OnDeviceTranslatorModelManager();
    for (final language in [_source(from), to.language]) {
      final code = language.bcpCode;
      if (await models.isModelDownloaded(code)) continue;
      onDownload?.call();
      // En données mobiles aussi : sinon il attendrait le Wi-Fi sans le dire.
      if (!await models.downloadModel(code, isWifiRequired: false)) {
        throw StateError('Translation model "$code" not downloaded');
      }
    }
  }

  /// Traduit les lignes une par une et rend (numéro de ligne, traduction) dès
  /// que chacune est prête. Cesser d'écouter arrête le travail.
  Stream<(int, String)> translate(
    List<String> lines,
    LyricsLanguage from,
    TranslationTarget to,
  ) async* {
    OnDeviceTranslator? engine;
    try {
      for (var i = 0; i < lines.length; i++) {
        final text = lines[i];
        // Une ligne en anglais passée dans le modèle chinois sortirait abîmée.
        if (!hasChineseOrJapanese(text)) continue;
        final key = (from, to, text);
        var result = _cache[key];
        if (result == null) {
          engine ??= OnDeviceTranslator(
            sourceLanguage: _source(from),
            targetLanguage: to.language,
          );
          result = _cache[key] = await engine.translateText(text);
        }
        yield (i, result);
      }
    } finally {
      await engine?.close();
    }
  }
}
