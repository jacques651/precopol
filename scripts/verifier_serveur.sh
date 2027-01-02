# Arrête la compilation si l'application ne serait pas reliée au vrai serveur,
# ou si une clé secrète allait y entrer.
node -e '
const fs = require("fs");
const stop = (message) => { console.error(message); process.exit(1); };
if (!fs.existsSync("serveur.json")) stop("serveur.json est absent : voir docs/SERVEUR.md.");
const c = JSON.parse(fs.readFileSync("serveur.json", "utf8"));
if (!/^https:\/\/[a-z0-9]+\.supabase\.co$/.test(c.SERVEUR_URL || "")) stop("SERVEUR_URL n est pas une adresse Supabase.");
if (!/^sb_publishable_/.test(c.SERVEUR_CLE_PUBLIQUE || "")) stop("SERVEUR_CLE_PUBLIQUE doit commencer par sb_publishable_.");
if (c.PUBLIC_TEST) stop("PUBLIC_TEST ouvre tous les espaces : à retirer de serveur.json.");
if (/sb_secret_|service_role/.test(JSON.stringify(c))) stop("Une clé secrète se trouve dans serveur.json : ne rien compiler.");
'
