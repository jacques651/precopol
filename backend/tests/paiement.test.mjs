import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';
import { ADMIN, ALICE, BOB, as, db, denied, one } from './base.mjs';

const start = 'select public.start_premium_payment($1) as pay';
const settle = 'select public.settle_premium_payment($1, $2, $3) as status';
const attach = 'select public.attach_premium_payment($1, $2, $3) as url';
const begin = async (user, plan) => (await as(user, start, [plan]))[0].pay;
// Comme la fonction du serveur, avec son rôle réel.
async function server(sql, params) {
  await db.exec('set local role service_role');
  try {
    return (await db.query(sql, params)).rows[0];
  } finally {
    await db.exec('reset role').catch(() => {});
  }
}
let month, year;

beforeEach(async () => {
  await as(ADMIN, "insert into public.premium_plans (name, duration_days, price) values ('Mensuel', 30, 2000), ('Annuel', 365, 15000)");
  month = (await one("select id from public.premium_plans where name = 'Mensuel'")).id;
  year = (await one("select id from public.premium_plans where name = 'Annuel'")).id;
  await as(ADMIN, 'update public.payment_settings set enabled = true');
});

test('le paiement est fermé au départ et seul l\'administrateur l\'ouvre', async () => {
  await as(ADMIN, 'update public.payment_settings set enabled = false');
  await as(BOB, 'update public.payment_settings set enabled = true');
  await denied(BOB, start, [month], /pas ouvert/);
  await denied(null, start, [month]);
});

test('le candidat ne peut ni se déclarer payé, ni changer le montant', async () => {
  const pay = await begin(BOB, month);
  assert.equal(pay.amount, 2000);
  await denied(BOB, settle, ['t1', true, 2000]);
  await denied(BOB, attach, [pay.id, 't1', 'https://p.test']);
  await denied(BOB, "select public.premium_payment_is_open('t1')");
  await denied(BOB, "update public.premium_payments set status = 'PAID'");
  await denied(BOB, 'select private.activate_premium($1, $1)', [pay.id]);
  assert.equal((await as(ALICE, 'select * from public.premium_payments')).length, 0);
  assert.equal((await as(ADMIN, 'select * from public.premium_payments')).length, 1);
});

test('un paiement reçu active le Premium une seule fois', async () => {
  const pay = await begin(BOB, month);
  await server(attach, [pay.id, 't1', 'https://p.test/1']);
  // Un second appui garde la première page.
  assert.equal((await server(attach, [pay.id, 't2', 'https://p.test/2'])).url, 'https://p.test/1');
  assert.equal((await begin(BOB, month)).id, pay.id);
  assert.deepEqual((await as(BOB, 'select public.my_open_payment_tokens() as t'))[0].t, ['t1']);
  assert.equal((await server(settle, ['t1', true, 2000])).status, 'PAID');
  assert.equal((await server(settle, ['t1', true, 2000])).status, 'PAID');
  assert.equal((await server(settle, ['t1', false, 2000])).status, 'PAID');
  const rows = await as(BOB, 'select * from public.premium_subscriptions');
  assert.equal(rows.length, 1);
  assert.equal(rows[0].status, 'ACTIVE');
  assert.equal(Math.round((rows[0].expires_at - rows[0].starts_at) / 864e5), 30);
  assert.deepEqual((await as(BOB, 'select public.my_open_payment_tokens() as t'))[0].t, []);
});

test('un montant différent n\'active rien', async () => {
  const pay = await begin(BOB, month);
  await server(attach, [pay.id, 't1', 'https://p.test/1']);
  await db.exec('savepoint s');
  await assert.rejects(server(settle, ['t1', true, 200]), /Montant inattendu/);
  await db.exec('rollback to savepoint s');
  assert.equal((await one('select status from public.premium_subscriptions')).status, 'PENDING');
});

test('un échec permet de recommencer', async () => {
  const pay = await begin(BOB, month);
  await server(attach, [pay.id, 't1', 'https://p.test/1']);
  assert.equal((await server(settle, ['t1', false, null])).status, 'FAILED');
  const again = await begin(BOB, month);
  assert.notEqual(again.id, pay.id);
  assert.equal(again.token, null);
});

test('changer d\'offre remplace la demande, et l\'ancienne page payée compte', async () => {
  const old = await begin(BOB, month);
  await server(attach, [old.id, 't1', 'https://p.test/1']);
  const next = await begin(BOB, year);
  assert.equal(next.amount, 15000);
  await server(attach, [next.id, 't2', 'https://p.test/2']);
  await server(settle, ['t1', true, 2000]);
  await server(settle, ['t2', true, 15000]);
  const { days } = await one("select extract(day from max(expires_at) - now())::int as days from public.premium_subscriptions where status = 'ACTIVE'");
  assert.equal(days, 395);
});

test('une demande activée à la main puis payée n\'est pas prolongée', async () => {
  const pay = await begin(BOB, month);
  await server(attach, [pay.id, 't1', 'https://p.test/1']);
  const { id } = await one('select id from public.premium_subscriptions');
  await as(ADMIN, 'select public.review_premium_request($1, true)', [id]);
  const before = (await one('select expires_at from public.premium_subscriptions')).expires_at;
  assert.equal((await server(settle, ['t1', true, 2000])).status, 'PAID');
  assert.deepEqual((await one('select expires_at from public.premium_subscriptions')).expires_at, before);
});

test('offre gratuite ou essais trop nombreux : pas de page de paiement', async () => {
  await as(ADMIN, "insert into public.premium_plans (name, duration_days, price) values ('Offert', 7, 0)");
  const free = (await one("select id from public.premium_plans where name = 'Offert'")).id;
  await denied(BOB, start, [free], /ne se paie pas en ligne/);
  for (let i = 0; i < 10; i++) {
    const pay = await begin(BOB, month);
    await server(attach, [pay.id, `t${i}`, 'https://p.test']);
    await server(settle, [`t${i}`, false, null]);
  }
  await denied(BOB, start, [month], /Trop d'essais/);
});
