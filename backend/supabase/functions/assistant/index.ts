// Point d'entrée Supabase Edge Functions. Secrets attendus : voir docs/SERVEUR.md.
import { creerRelais } from './relais.ts';

const lire = (nom: string) => Deno.env.get(nom)?.trim() ?? '';

Deno.serve(creerRelais({
  serveur: lire('SUPABASE_URL'),
  adresse: lire('IA_ADRESSE'),
  cle: lire('IA_CLE'),
  modele: lire('IA_MODELE'),
  champLongueur: lire('IA_CHAMP_LONGUEUR') || 'max_tokens',
}));
