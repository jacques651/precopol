/// Adresse du serveur commun (Supabase), fournie à la compilation :
/// `--dart-define-from-file=serveur.json` (voir docs/SERVEUR.md).
///
/// Sans elle, l'application fonctionne comme avant, seulement sur l'appareil.
/// La clé attendue est la clé PUBLIQUE (« publishable ») : ce sont les règles
/// du serveur qui protègent les données. Ne jamais y mettre la clé secrète.
abstract final class ServerConfig {
  static const String url = String.fromEnvironment('SERVEUR_URL');
  static const String publicKey =
      String.fromEnvironment('SERVEUR_CLE_PUBLIQUE');

  /// À activer quand le serveur peut envoyer des e-mails aux utilisateurs.
  static const bool emailEnabled = bool.fromEnvironment('SERVEUR_EMAIL');

  static const bool isConfigured = url != '' && publicKey != '';
}
