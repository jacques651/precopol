// Relais entre l'application et le fournisseur d'IA.
//
// La clé reste ici, dans les secrets du serveur. La base vérifie le compte et
// ses limites avant chaque appel payant.

export type Reglages = {
  serveur: string; // Adresse du projet Supabase
  adresse: string; // API au format « chat/completions », par exemple https://…/v1
  cle: string;
  modele: string;
  champLongueur: string; // max_tokens, ou max_completion_tokens selon le modèle
};

const LONGUEUR_MAX = 4000;
const TEXTE_MAX = 60_000;
const IMAGE_MAX = 6_000_000;
const DELAI = 120_000;

const entetes = {
  'access-control-allow-origin': '*',
  'access-control-allow-headers':
    'authorization, apikey, content-type, x-client-info, x-region',
  'access-control-allow-methods': 'POST, OPTIONS',
};

const repondre = (status: number, corps: unknown) =>
  new Response(JSON.stringify(corps), {
    status,
    headers: { ...entetes, 'content-type': 'application/json' },
  });
const refuser = (status: number, message: string) => repondre(status, { erreur: message });

/** Ne garde que les champs connus. Null si la demande n'est pas acceptable. */
function lireDemande(corps: any) {
  const system = corps?.system;
  if (typeof system !== 'string') return null;
  const parties = typeof corps.user === 'string'
    ? [{ type: 'text', text: corps.user }]
    : corps.user;
  if (!Array.isArray(parties) || parties.length === 0 || parties.length > 4) return null;

  let texte = system.length;
  let image = 0;
  const contenu = [];
  for (const partie of parties) {
    if (partie?.type === 'text' && typeof partie.text === 'string') {
      texte += partie.text.length;
      contenu.push({ type: 'text', text: partie.text });
    } else if (partie?.type === 'image_url') {
      const url = partie.image_url?.url;
      // Pas d'adresse web : le fournisseur irait la lire pour un inconnu.
      if (typeof url !== 'string' || !/^data:image\/(png|jpeg|webp|gif);base64,/.test(url)) return null;
      image += url.length;
      contenu.push({ type: 'image_url', image_url: { url } });
    } else {
      return null;
    }
  }
  if (texte > TEXTE_MAX || image > IMAGE_MAX) return null;
  const longueur = Number.isInteger(corps.max_tokens) && corps.max_tokens > 0
    ? Math.min(corps.max_tokens, LONGUEUR_MAX)
    : 2000;
  const seulTexte = contenu.length === 1 && contenu[0].type === 'text';
  return { system, user: seulTexte ? contenu[0].text : contenu, longueur };
}

export function creerRelais(reglages: Reglages, appeler: typeof fetch = fetch) {
  return async (demande: Request): Promise<Response> => {
    if (demande.method === 'OPTIONS') return new Response(null, { status: 204, headers: entetes });
    if (demande.method !== 'POST') return refuser(405, 'Méthode refusée.');
    const compte = demande.headers.get('authorization');
    const cleApplication = demande.headers.get('apikey');
    if (!compte || !cleApplication) return refuser(401, 'Connexion requise.');
    if (!reglages.adresse || !reglages.cle || !reglages.modele) {
      return refuser(503, "L'assistant en ligne n'est pas encore réglé.");
    }
    const lue = lireDemande(await demande.json().catch(() => null));
    if (!lue) return refuser(400, 'Cette demande est trop longue ou incomplète.');

    // La base reconnaît le compte, puis compte la question ou la refuse.
    try {
      const droit = await appeler(`${reglages.serveur}/rest/v1/rpc/take_ai_request`, {
        method: 'POST',
        headers: { authorization: compte, apikey: cleApplication, 'content-type': 'application/json' },
        body: '{}',
      });
      if (!droit.ok) {
        const erreur = await droit.json().catch(() => null);
        return erreur?.code === 'P0001'
          ? refuser(429, erreur.message)
          : refuser(401, 'Reconnectez-vous pour utiliser l\'assistant.');
      }
    } catch {
      return refuser(503, 'Le serveur ne répond pas. Réessayez plus tard.');
    }

    try {
      const reponse = await appeler(
        `${reglages.adresse.replace(/\/+$/, '')}/chat/completions`, {
          method: 'POST',
          headers: { authorization: `Bearer ${reglages.cle}`, 'content-type': 'application/json' },
          body: JSON.stringify({
            model: reglages.modele,
            [reglages.champLongueur]: lue.longueur,
            messages: [
              { role: 'system', content: lue.system },
              { role: 'user', content: lue.user },
            ],
          }),
          signal: AbortSignal.timeout(DELAI),
        });
      if (!reponse.ok) {
        // Le détail reste dans le journal du serveur.
        console.error('fournisseur', reponse.status, (await reponse.text()).slice(0, 500));
        return refuser(502, "L'assistant n'a pas pu répondre. Réessayez plus tard.");
      }
      const contenu = (await reponse.json())?.choices?.[0]?.message?.content;
      const texte = Array.isArray(contenu)
        ? contenu.map((partie: any) => partie?.text ?? '').join('')
        : contenu;
      if (typeof texte !== 'string' || !texte.trim()) {
        return refuser(502, "L'assistant a renvoyé une réponse vide. Réessayez.");
      }
      return repondre(200, { answer: texte.trim() });
    } catch (erreur) {
      console.error('fournisseur', erreur);
      return refuser(502, "L'assistant n'a pas pu répondre. Réessayez plus tard.");
    }
  };
}
