#!/usr/bin/env bash
# Crée, une seule fois, la clé qui signe l'application Android.
# Sans cette clé, aucune mise à jour ne s'installe plus sur les téléphones : en
# garder une copie ailleurs que sur cet ordinateur. Elle ne va jamais dans le
# dépôt, qui est public. Usage : creer_cle_android.sh DOSSIER
set -euo pipefail
cd "$(dirname "$0")/.."
dossier="${1:?Indiquer le dossier où garder la clé, hors du projet}"
if [ -e android/key.properties ] || [ -e "$dossier/preco-pol.jks" ]; then
  echo "Une clé existe déjà : rien n'est changé." >&2
  exit 1
fi
mkdir -p "$dossier"
chemin="$(cd "$dossier" && (pwd -W 2>/dev/null || pwd))"
export CLE_MDP
CLE_MDP="$(node -e 'console.log(require("crypto").randomBytes(24).toString("hex"))')"
keytool -genkeypair -keystore "$chemin/preco-pol.jks" -storetype PKCS12 \
  -alias preco-pol -keyalg RSA -keysize 4096 -validity 10950 \
  -storepass:env CLE_MDP -keypass:env CLE_MDP -dname "CN=PRECO-POL"
printf 'storeFile=%s\nstorePassword=%s\nkeyAlias=preco-pol\nkeyPassword=%s\n' \
  "$chemin/preco-pol.jks" "$CLE_MDP" "$CLE_MDP" > "$dossier/key.properties"
cp "$dossier/key.properties" android/key.properties
echo "Clé créée. Copier tout le dossier « $chemin » sur une clé USB."
