/// Version de test publique, limitée au parcours candidat.
///
/// Compiler avec `--dart-define=PUBLIC_TEST=true`. L'accès formateur et
/// administrateur disparaît et les fonctions qui attendent un serveur sont
/// annoncées « Bientôt disponible ».
const bool kPublicTest = bool.fromEnvironment('PUBLIC_TEST');
