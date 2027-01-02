#!/usr/bin/env bash
# Compile l'application Android, reliée au serveur commun, et la place dans
# build/web, à lancer APRÈS scripts/compiler_web.sh.
# L'APK va dans assets/ : Render ne publie pas les .apk posés à la racine.
# Il faut la clé de signature (voir scripts/creer_cle_android.sh) : sans elle,
# Android refuserait ensuite toute mise à jour.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/verifier_serveur.sh
if [ ! -f android/key.properties ]; then
  echo "android/key.properties est absent : lancer scripts/creer_cle_android.sh, ou remettre la copie gardée." >&2
  exit 1
fi
# gradle.properties réserve 8 Go : trop pour un poste de 12 Go.
export GRADLE_OPTS="-Dorg.gradle.jvmargs=-Xmx2560m -Dorg.gradle.workers.max=2"
flutter build apk --release --target-platform android-arm,android-arm64 \
  --dart-define-from-file=serveur.json
apk=build/app/outputs/flutter-apk/app-release.apk
mkdir -p build/web/assets/telechargement
cp "$apk" build/web/assets/telechargement/preco-pol.apk
taille=$(( ($(stat -c %s "$apk") + 500000) / 1000000 ))
sed "s/@TAILLE@/$taille/" web/telecharger.html > build/web/telecharger.html
