#!/usr/bin/env bash
# Compile la version de test publique (parcours candidat seulement).
# Résultat dans build/web, à publier sur la branche gh-pages.
set -euo pipefail
cd "$(dirname "$0")/.."
# Git Bash transformerait /precopol/ en chemin Windows.
export MSYS_NO_PATHCONV=1
flutter build web --release --no-wasm-dry-run --no-web-resources-cdn \
  --base-href /precopol/ --dart-define=PUBLIC_TEST=true
# Version de test : à ne pas référencer dans les moteurs de recherche.
sed -i 's#<head>#<head><meta name="robots" content="noindex">#' build/web/index.html
touch build/web/.nojekyll
