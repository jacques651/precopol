/// Version de test publique, ouverte sauf l'espace administrateur.
///
/// Compiler avec `--dart-define=PUBLIC_TEST=true`. Chacun entre sans code dans
/// les espaces candidat et formateur et lit les contenus Premium. Rien ne quitte l'appareil :
/// cette version ne se relie jamais au serveur commun (voir `ServerConfig`).
const bool kPublicTest = bool.fromEnvironment('PUBLIC_TEST');
