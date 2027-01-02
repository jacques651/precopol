#!/usr/bin/env bash
# Compile le site, relié au serveur commun. Résultat dans build/web.
# Il faut serveur.json (voir docs/SERVEUR.md) à la racine du projet.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/verifier_serveur.sh
# Git Bash transformerait / en chemin Windows.
export MSYS_NO_PATHCONV=1
flutter build web --release --no-wasm-dry-run --no-web-resources-cdn \
  --base-href "${BASE_HREF:-/}" --dart-define-from-file=serveur.json
touch build/web/.nojekyll
