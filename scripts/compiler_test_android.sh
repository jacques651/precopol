#!/usr/bin/env bash
# Compile l'application Android de test (trois espaces ouverts) et la
# place dans build/web, à lancer APRÈS scripts/compiler_test_web.sh.
# L'APK va dans assets/ : Render ne publie pas les .apk posés à la racine.
# Il est signé avec la clé de débogage de cet ordinateur : pour les tests
# uniquement, et les mises à jour doivent être compilées sur ce même poste.
set -euo pipefail
cd "$(dirname "$0")/.."
# Jamais reliée au serveur commun : tout y est ouvert à tout le monde.
# gradle.properties réserve 8 Go : trop pour un poste de 12 Go.
export GRADLE_OPTS="-Dorg.gradle.jvmargs=-Xmx2560m -Dorg.gradle.workers.max=2"
flutter build apk --release --target-platform android-arm,android-arm64 \
  --dart-define=PUBLIC_TEST=true
apk=build/app/outputs/flutter-apk/app-release.apk
mkdir -p build/web/assets/telechargement
cp "$apk" build/web/assets/telechargement/preco-pol-test.apk
taille=$(( ($(stat -c %s "$apk") + 500000) / 1000000 ))
sed "s/@TAILLE@/$taille/" web/telecharger.html > build/web/telecharger.html
