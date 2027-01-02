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
# Tant que l'application Android n'est pas compilée, la page de téléchargement ne
# propose rien ; scripts/compiler_android.sh remet la page complète.
node -e '
const fs = require("fs");
const page = "build/web/telecharger.html";
const html = fs.readFileSync(page, "utf8").replace(/<!-- apk -->[^]*<!-- fin apk -->/,
  "<section><p>L’application Android arrive bientôt. En attendant, utilisez la <a href=\"./\">version en ligne</a>.</p></section>");
if (html.includes("@TAILLE@")) throw new Error("La page de téléchargement a changé.");
fs.writeFileSync(page, html);
'
