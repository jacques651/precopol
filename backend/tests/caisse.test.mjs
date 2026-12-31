import assert from 'node:assert/strict';
import { test } from 'node:test';
import { creerCaisse } from '../supabase/functions/paiement/caisse.ts';

const reglages = {
  serveur: 'https://base.test', cleServeur: 'sb_secret_essai',
  fournisseur: 'https://pay.test/sandbox-api/v1',
  clePrincipale: 'maitre', clePrivee: 'test_private_x', jeton: 'jeton',
};
const json = (corps, status = 200) => new Response(JSON.stringify(corps), { status });
const facture = (status, plus = {}) => json({
  response_code: '00', status, mode: 'test',
  invoice: { token: 'test_abc', total_amount: '2000' }, ...plus,
});
const compte = { authorization: 'Bearer awa', apikey: 'publique', 'content-type': 'application/json' };

/** [reponses] : nom de fonction de la base, « create » ou « confirm ». */
function caisse(reponses = {}, avec = {}) {
  const appels = [];
  const defaut = {
    start_premium_payment: () => json({ id: 'p1', amount: 2000, plan: 'Mensuel', token: null, url: null }),
    attach_premium_payment: () => json('https://pay.test/sandbox-checkout/invoice/test_abc'),
    settle_premium_payment: () => json('PAID'),
    premium_payment_is_open: () => json(true),
    my_open_payment_tokens: () => json(['test_abc']),
    create: () => json({ response_code: '00', token: 'test_abc', response_text: 'https://pay.test/sandbox-checkout/invoice/test_abc' }),
    confirm: () => facture('completed'),
    ...reponses,
  };
  const traiter = creerCaisse({ ...reglages, ...avec }, async (url, options) => {
    const nom = url.match(/rpc\/(\w+)$|checkout-invoice\/(\w+)/).slice(1).find(Boolean);
    appels.push({ nom, url, headers: options.headers, corps: options.body && JSON.parse(options.body) });
    return defaut[nom]();
  });
  const envoyer = async (body, headers = compte) => {
    const r = await traiter(new Request('https://f.test', { method: 'POST', headers, body }));
    return { status: r.status, corps: await r.json() };
  };
  const noms = () => appels.map((a) => a.nom);
  return { appels, noms, traiter, envoyer };
}
const demarrer = JSON.stringify({ action: 'start', plan: 'offre', amount: 1 });
const verifier = JSON.stringify({ action: 'check' });
const formulaire = { 'content-type': 'application/x-www-form-urlencoded' };

test('la facture porte le montant de la base et les moyens du Burkina', async () => {
  const c = caisse();
  const { status, corps } = await c.envoyer(demarrer);
  assert.deepEqual([status, corps], [200, { id: 'p1', amount: 2000, url: 'https://pay.test/sandbox-checkout/invoice/test_abc' }]);
  const [debut, creation, attache] = c.appels;
  assert.equal(debut.headers.authorization, 'Bearer awa');
  assert.equal(creation.corps.invoice.total_amount, 2000);
  assert.deepEqual(creation.corps.invoice.channels, ['orange-money-burkina', 'moov-burkina-faso']);
  assert.equal(attache.headers.apikey, 'sb_secret_essai');
  assert.equal(attache.headers.authorization, undefined);
  // Rien du compte ne part chez PayDunya, et aucune clé ne revient.
  assert.doesNotMatch(JSON.stringify(creation), /awa|sb_secret/);
  assert.doesNotMatch(JSON.stringify(corps), /maitre|private|sb_secret/);
});

test('sans clé d\'essai, rien ne part', async () => {
  for (const [avec, message] of [
    [{ clePrivee: 'live_private_x' }, /essai/], [{ clePrivee: '' }, /pas encore réglé/]]) {
    const c = caisse({}, avec);
    const { status, corps } = await c.envoyer(demarrer);
    assert.equal(status, 503);
    assert.match(corps.erreur, message);
    assert.equal(c.appels.length, 0);
  }
});

test('la vérification enregistre l\'état lu chez PayDunya', async () => {
  for (const [etat, paid] of [['completed', true], ['cancelled', false], ['failed', false]]) {
    const c = caisse({ confirm: () => facture(etat) });
    assert.equal((await c.envoyer(verifier)).status, 200);
    assert.deepEqual(c.appels.at(-1).corps, { pay_token: 'test_abc', paid, paid_amount: 2000 });
  }
  const attente = caisse({ confirm: () => facture('pending') });
  assert.deepEqual((await attente.envoyer(verifier)).corps, { states: ['PENDING'] });
  assert.deepEqual(attente.noms(), ['my_open_payment_tokens', 'confirm']);
});

test('une réponse qui ne correspond pas n\'active rien', async () => {
  for (const confirm of [
    () => facture('completed', { mode: 'live' }),
    () => facture('completed', { invoice: { token: 'test_autre', total_amount: 2000 } }),
    () => json({ response_code: '4004' }), () => json({}, 500)]) {
    const c = caisse({ confirm });
    assert.equal((await c.envoyer(verifier)).status, 502);
    assert.equal(c.noms().includes('settle_premium_payment'), false);
  }
});

test('un faux signal de paiement est relu à la source', async () => {
  const signal = new URLSearchParams({ 'data[status]': 'completed', 'data[invoice][token]': 'test_abc' }).toString();
  const c = caisse({ confirm: () => facture('pending') });
  assert.equal((await c.envoyer(signal, formulaire)).status, 200);
  assert.deepEqual(c.noms(), ['premium_payment_is_open', 'confirm']);
  const inconnu = caisse({ premium_payment_is_open: () => json(false) });
  await inconnu.envoyer(signal, formulaire);
  assert.deepEqual(inconnu.noms(), ['premium_payment_is_open']);
  const vide = caisse();
  await vide.envoyer('data[invoice][token]=../../x', formulaire);
  assert.equal(vide.appels.length, 0);
});

test('une page ouverte est reprise, une page annulée est remplacée', async () => {
  const ouverte = { id: 'p1', amount: 2000, plan: 'Mensuel', token: 'test_abc', url: 'https://pay.test/ancienne' };
  const reprise = caisse({ start_premium_payment: () => json(ouverte), confirm: () => facture('pending') });
  assert.equal((await reprise.envoyer(demarrer)).corps.url, 'https://pay.test/ancienne');
  assert.equal(reprise.noms().includes('create'), false);
  let tour = 0;
  const remplacee = caisse({
    start_premium_payment: () => json(tour++ ? { ...ouverte, id: 'p2', token: null, url: null } : ouverte),
    confirm: () => facture('cancelled'), settle_premium_payment: () => json('FAILED'),
  });
  assert.equal((await remplacee.envoyer(demarrer)).corps.id, 'p2');
  assert.equal(remplacee.noms().filter((n) => n === 'create').length, 1);
});

test('refus clairs pour le candidat, détails gardés sur le serveur', async () => {
  const ferme = caisse({ start_premium_payment: () => json({ code: 'P0001', message: 'Le paiement en ligne n\'est pas ouvert.' }, 400) });
  assert.deepEqual(await ferme.envoyer(demarrer), { status: 409, corps: { erreur: 'Le paiement en ligne n\'est pas ouvert.' } });
  assert.equal((await caisse().envoyer(demarrer, { 'content-type': 'application/json' })).status, 401);
  assert.equal((await caisse().envoyer('{}')).status, 400);
  // Une page hors de PayDunya ne serait jamais ouverte.
  const ailleurs = caisse({ create: () => json({ response_code: '00', token: 't', response_text: 'https://piege.test/x' }) });
  assert.equal((await ailleurs.envoyer(demarrer)).status, 502);
  assert.equal(ailleurs.noms().includes('attach_premium_payment'), false);
  const retour = await caisse().traiter(new Request('https://f.test?token=x'));
  assert.match(await retour.text(), /revenir dans PRECO-POL/);
});
