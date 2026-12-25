import 'acrcloud.dart';
import 'library.dart';
import 'sources.dart';
import 'translator.dart';

/// Ce dont les écrans ont besoin, remplaçable dans les tests.
class Services {
  Services({
    required this.library,
    MusicSources? sources,
    AcrCloud? acr,
    CredentialsStore? credentials,
    Translator? translator,
  }) : sources = sources ?? MusicSources(),
       acr = acr ?? AcrCloud(),
       credentials = credentials ?? CredentialsStore(),
       translator = translator ?? Translator();

  final Library library;
  final MusicSources sources;
  final AcrCloud acr;
  final CredentialsStore credentials;
  final Translator translator;
}
