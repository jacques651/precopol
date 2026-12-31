/// Version de test publique, entièrement ouverte.
///
/// Compiler avec `--dart-define=PUBLIC_TEST=true`. Chacun entre sans code dans
/// les trois espaces et lit les contenus Premium. Rien ne quitte l'appareil :
/// cette version ne se relie jamais au serveur commun (voir `ServerConfig`).
const bool kPublicTest = bool.fromEnvironment('PUBLIC_TEST');
