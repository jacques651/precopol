import assert from 'node:assert/strict';
import { test } from 'node:test';
import { creerRelais } from '../supabase/functions/assistant/relais.ts';

const reglages = {
  serveur: 'https://base.test', adresse: 'https://ia.test/v1/', cle: 'cle-de-test',
  modele: 'modele', champLongueur: 'max_tokens',
};
const json = (corps, status = 200) => new Response(JSON.stringify(corps), { status });

function relais({ droit = () => json({}), ia = () => json({ choices: [{ message: { content: ' Bonjour ' } }] }), avec = {} } = {}) {
  const appels = [];
  const traiter = creerRelais({ ...reglages, ...avec }, async (url, options) => {
    appels.push({ url, ...options, body: JSON.parse(options.body) });
    return url.startsWith(reglages.serveur) ? droit() : ia();
  });
  const envoyer = async (corps, headers = { authorization: 'Bearer awa', apikey: 'publique' }) => {
    const reponse = await traiter(new Request('https://f.test', {
      method: 'POST', headers, body: JSON.stringify(corps),
    }));
    return { status: reponse.status, texte: await reponse.text() };
  };
  return { appels, envoyer };
}
const question = { system: 'Règles', user: 'Question', max_tokens: 99999 };

test('la question est comptée, puis envoyée avec la clé du serveur', async () => {
  const { appels, envoyer } = relais();
  const { status, texte } = await envoyer({ ...question, model: 'le-plus-cher' });
  assert.deepEqual([status, JSON.parse(texte)], [200, { answer: 'Bonjour' }]);
  assert.equal(appels[0].url, 'https://base.test/rest/v1/rpc/take_ai_request');
  assert.equal(appels[0].headers.authorization, 'Bearer awa');
  assert.equal(appels[1].url, 'https://ia.test/v1/chat/completions');
  assert.equal(appels[1].headers.authorization, 'Bearer cle-de-test');
  assert.equal(appels[1].body.model, 'modele');
  assert.equal(appels[1].body.max_tokens, 4000);
  // La clé du compte ne part jamais chez le fournisseur.
  assert.equal(JSON.stringify(appels[1]).includes('awa'), false);
});

test('sans droit, le fournisseur payant n\'est jamais appelé', async () => {
  const cas = [
    [() => json({ code: 'P0001', message: 'Revenez demain.' }, 400), 429, /demain/],
    [() => json({ code: '42501', message: 'x' }, 403), 401, /Reconnectez/],
    [() => { throw new Error('coupure'); }, 503, /ne répond pas/],
  ];
  for (const [droit, attendu, message] of cas) {
    const { appels, envoyer } = relais({ droit });
    const { status, texte } = await envoyer(question);
    assert.equal(status, attendu);
    assert.match(texte, message);
    assert.equal(appels.length, 1);
  }
});

test('une demande anormale n\'est ni comptée ni envoyée', async () => {
  const image = (url) => ({ system: '', user: [{ type: 'image_url', image_url: { url } }] });
  for (const corps of [null, {}, { system: 'a' }, { system: 'a', user: [] },
    { system: 'a', user: 'x'.repeat(60_001) }, image('https://ailleurs.test/i.png')]) {
    const { appels, envoyer } = relais();
    assert.equal((await envoyer(corps)).status, 400);
    assert.equal(appels.length, 0);
  }
  const { appels, envoyer } = relais();
  assert.equal((await envoyer(question, { apikey: 'publique' })).status, 401);
  assert.equal(appels.length, 0);
  assert.equal((await envoyer(image('data:image/png;base64,AAAA'))).status, 200);
});

test('ni la clé ni le détail du fournisseur ne sortent', async (t) => {
  t.mock.method(console, 'error', () => {});
  for (const ia of [
    () => json({ error: { message: 'clé cle-de-test invalide' } }, 401),
    () => json({ choices: [] }),
    () => { throw new Error('cle-de-test'); },
  ]) {
    const { status, texte } = await relais({ ia }).envoyer(question);
    assert.equal(status, 502);
    assert.equal(texte.includes('cle-de-test'), false);
  }
  const vide = relais({ avec: { cle: '' } });
  assert.equal((await vide.envoyer(question)).status, 503);
  assert.equal(vide.appels.length, 0);
});
