// Point d'entrée Supabase Edge Functions. Secrets attendus : voir docs/SERVEUR.md.
import { creerCaisse } from './caisse.ts';

const lire = (nom: string) => Deno.env.get(nom)?.trim() ?? '';

Deno.serve(creerCaisse({
  serveur: lire('SUPABASE_URL'),
  // Nouvelles clés d'abord, ancienne clé sinon. Supabase les fournit lui-même.
  cleServeur: JSON.parse(lire('SUPABASE_SECRET_KEYS') || '{}').default ??
    lire('SUPABASE_SERVICE_ROLE_KEY'),
  // Adresse d'essai de PayDunya, écrite ici exprès : passer aux vrais
  // paiements demande une modification relue du code.
  fournisseur: 'https://app.paydunya.com/sandbox-api/v1',
  clePrincipale: lire('PAYDUNYA_CLE_PRINCIPALE'),
  clePrivee: lire('PAYDUNYA_CLE_PRIVEE'),
  jeton: lire('PAYDUNYA_JETON'),
}));
