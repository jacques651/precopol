// Paiement du Premium par Orange Money ou Moov Money, chez PayDunya.
//
// Les clés restent ici, dans les secrets du serveur. L'application choisit une
// offre ; la base donne le montant ; seul l'état relu chez PayDunya compte.

export type Reglages = {
  serveur: string; // Adresse du projet Supabase
  cleServeur: string; // Clé secrète que Supabase fournit à la fonction
  fournisseur: string; // API de PayDunya
  clePrincipale: string;
  clePrivee: string;
  jeton: string;
};

const DELAI = 20_000;
const MOYENS = ['orange-money-burkina', 'moov-burkina-faso'];
const INDISPONIBLE = 'Le service de paiement ne répond pas. Réessayez plus tard.';

const entetes = {
  'access-control-allow-origin': '*',
  'access-control-allow-headers':
    'authorization, apikey, content-type, x-client-info, x-region',
  'access-control-allow-methods': 'GET, POST, OPTIONS',
};

const repondre = (status: number, corps: unknown) =>
  new Response(JSON.stringify(corps), {
    status,
    headers: { ...entetes, 'content-type': 'application/json' },
  });

/** Refus dont le message peut être montré au candidat. */
class Refus extends Error {
  status: number;
  constructor(status: number, message: string) {
    super(message);
    this.status = status;
  }
}

/** Jeton de facture, dans le formulaire envoyé par PayDunya. */
function jetonNotifie(corps: string): string | null {
  const champs = new URLSearchParams(corps);
  let jeton = champs.get('data[invoice][token]');
  if (!jeton) {
    try {
      jeton = JSON.parse(champs.get('data') ?? '')?.invoice?.token;
    } catch {
      return null;
    }
  }
  return typeof jeton === 'string' && /^[\w-]{1,100}$/.test(jeton) ? jeton : null;
}

export function creerCaisse(reglages: Reglages, appeler: typeof fetch = fetch) {
  const adresse = reglages.fournisseur.replace(/\/+$/, '');

  async function base(fonction: string, corps: unknown, headers: Record<string, string>) {
    const reponse = await appeler(`${reglages.serveur}/rest/v1/rpc/${fonction}`, {
      method: 'POST',
      headers: { ...headers, 'content-type': 'application/json' },
      body: JSON.stringify(corps),
      signal: AbortSignal.timeout(DELAI),
    });
    const lu = await reponse.json().catch(() => null);
    if (reponse.ok) return lu;
    if (lu?.code === 'P0001' || lu?.code === 'P0002') throw new Refus(409, lu.message);
    if (reponse.status === 401 || reponse.status === 403) {
      throw new Refus(401, 'Reconnectez-vous pour payer.');
    }
    throw new Error(`base ${fonction} ${reponse.status}`);
  }

  // Une ancienne clé est un jeton signé, que la base attend aussi en en-tête.
  const commeServeur: Record<string, string> = {
    apikey: reglages.cleServeur,
    ...(reglages.cleServeur.startsWith('eyJ')
      ? { authorization: `Bearer ${reglages.cleServeur}` }
      : {}),
  };

  async function paydunya(chemin: string, corps?: unknown) {
    const reponse = await appeler(`${adresse}/checkout-invoice/${chemin}`, {
      method: corps ? 'POST' : 'GET',
      headers: {
        'content-type': 'application/json',
        'PAYDUNYA-MASTER-KEY': reglages.clePrincipale,
        'PAYDUNYA-PRIVATE-KEY': reglages.clePrivee,
        'PAYDUNYA-TOKEN': reglages.jeton,
      },
      ...(corps ? { body: JSON.stringify(corps) } : {}),
      signal: AbortSignal.timeout(DELAI),
    });
    const lu = await reponse.json().catch(() => null);
    if (!reponse.ok || lu?.response_code !== '00') {
      throw new Error(`paydunya ${reponse.status} ${lu?.response_code} ${lu?.response_text}`);
    }
    return lu;
  }

  /** Relit une facture chez PayDunya et enregistre son issue. */
  async function relire(jeton: string): Promise<string> {
    const lu = await paydunya(`confirm/${encodeURIComponent(jeton)}`);
    if (lu.invoice?.token !== jeton || lu.mode !== 'test') {
      throw new Error('paydunya : réponse qui ne correspond pas à la facture');
    }
    const etat = String(lu.status).toLowerCase();
    if (etat !== 'completed' && etat !== 'cancelled' && etat !== 'failed') return 'PENDING';
    return await base('settle_premium_payment', {
      pay_token: jeton,
      paid: etat === 'completed',
      paid_amount: Number(lu.invoice.total_amount),
    }, commeServeur);
  }

  async function commencer(offre: string, compte: Record<string, string>) {
    let paiement = await base('start_premium_payment', { target_plan: offre }, compte);
    if (paiement.token) {
      const etat = await relire(paiement.token);
      if (etat !== 'FAILED') return { id: paiement.id, url: paiement.url, amount: paiement.amount };
      // La page précédente a été annulée : il en faut une autre.
      paiement = await base('start_premium_payment', { target_plan: offre }, compte);
    }
    const ici = `${reglages.serveur}/functions/v1/paiement`;
    const facture = await paydunya('create', {
      invoice: {
        total_amount: paiement.amount,
        description: `Premium PRECO-POL · ${paiement.plan}`,
        channels: MOYENS,
      },
      store: { name: 'PRECO-POL' },
      actions: { callback_url: ici, return_url: ici, cancel_url: ici },
    });
    const page = String(facture.response_text);
    if (typeof facture.token !== 'string' || !URL.canParse(page) ||
        new URL(page).origin !== new URL(adresse).origin) {
      throw new Error('paydunya : page de paiement inattendue');
    }
    const url = await base('attach_premium_payment', {
      target_payment: paiement.id, new_token: facture.token, new_url: page,
    }, commeServeur);
    return { id: paiement.id, url, amount: paiement.amount };
  }

  async function traiter(demande: Request): Promise<Response> {
    if (demande.method === 'OPTIONS') return new Response(null, { status: 204, headers: entetes });
    if (demande.method === 'GET') {
      // Page de retour après le paiement. Elle n'affirme rien : l'application
      // vérifie elle-même.
      return new Response('Vous pouvez fermer cette page et revenir dans PRECO-POL.', {
        headers: { 'content-type': 'text/plain; charset=utf-8' },
      });
    }
    if (demande.method !== 'POST') throw new Refus(405, 'Méthode refusée.');
    if (!reglages.clePrincipale || !reglages.clePrivee || !reglages.jeton || !reglages.cleServeur) {
      throw new Refus(503, "Le paiement en ligne n'est pas encore réglé.");
    }
    // Barrière volontaire : aucune vraie somme avant l'accord du responsable.
    if (!reglages.clePrivee.startsWith('test_')) {
      throw new Refus(503, 'Seul le paiement d\'essai est autorisé.');
    }

    if (demande.headers.get('content-type')?.startsWith('application/x-www-form-urlencoded')) {
      // Simple signal, que n'importe qui peut imiter : seul le jeton est lu.
      const jeton = jetonNotifie((await demande.text()).slice(0, 50_000));
      if (jeton && await base('premium_payment_is_open', { pay_token: jeton }, commeServeur)) {
        await relire(jeton);
      }
      return repondre(200, { recu: true });
    }

    const autorisation = demande.headers.get('authorization');
    const apikey = demande.headers.get('apikey');
    if (!autorisation || !apikey) throw new Refus(401, 'Connexion requise.');
    const compte = { authorization: autorisation, apikey };
    const corps = await demande.json().catch(() => null);
    if (corps?.action === 'start' && typeof corps.plan === 'string') {
      return repondre(200, await commencer(corps.plan, compte));
    }
    if (corps?.action === 'check') {
      const etats = [];
      for (const jeton of await base('my_open_payment_tokens', {}, compte)) {
        etats.push(await relire(jeton));
      }
      return repondre(200, { states: etats });
    }
    throw new Refus(400, 'Demande incomplète.');
  }

  return async (demande: Request): Promise<Response> => {
    try {
      return await traiter(demande);
    } catch (erreur) {
      if (erreur instanceof Refus) return repondre(erreur.status, { erreur: erreur.message });
      // Le détail reste dans le journal du serveur.
      console.error('paiement', erreur);
      return repondre(502, { erreur: INDISPONIBLE });
    }
  };
}
