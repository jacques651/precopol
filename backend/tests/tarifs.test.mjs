import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';
import { ADMIN, ALICE, BOB, as, db, denied, one } from './base.mjs';

const addPlan = `insert into public.premium_plans (name, duration_days, price, audience)
  values ($1, $2, $3, $4) returning id`;
const plan = async (...values) => (await as(ADMIN, addPlan, values))[0].id;
const ask = async (user, id) => (await as(user, 'select public.request_premium($1) id', [id]))[0].id;
const review = 'select public.review_premium_request($1, $2)';
const access = async (user) => (await as(user, 'select public.my_trainer_access() a'))[0].a;
const savePrices = 'select public.save_my_trainer_prices($1)';
const days = (from, to) => Math.round((new Date(to) - new Date(from)) / 864e5);
const over = /essai ou votre abonnement est terminé/;
const closed = /pas de nouvelles demandes/;
/** L'essai commencé aujourd'hui se trouve fini. */
const endTrial = () => db.query(
  "update public.payment_settings set trainer_billing_since = now() - interval '15 days'");

// ALICE est formatrice, BOB est candidat.
beforeEach(() => db.query(
  "update public.profiles set role = 'FORMATEUR', trainer_name = 'Centre Alice' where id = $1", [ALICE]));

test('modifier ou supprimer une formule ne change pas les demandes envoyées', async () => {
  const id = await plan('Semaine', 7, 500, 'CANDIDAT');
  const asked = await ask(BOB, id);
  await as(ADMIN, "update public.premium_plans set name = 'Jour', duration_days = 1, price = 900 where id = $1", [id]);
  await as(ADMIN, 'update public.premium_plans set deleted = true where id = $1', [id]);
  await as(ADMIN, review, [asked, true]);
  const row = await one('select * from public.premium_subscriptions');
  assert.equal(row.plan_name, 'Semaine');
  assert.equal(Number(row.price), 500);
  assert.equal(days(row.starts_at, row.expires_at), 7);
  await denied(BOB, 'select public.request_premium($1)', [id], /plus proposée/);
});

test('un formateur ou un candidat ne touche pas aux formules', async () => {
  const id = await plan('Mois', 30, 2000, 'CANDIDAT');
  for (const user of [ALICE, BOB]) {
    await denied(user, addPlan, ['X', 1, 0, 'FORMATEUR']);
    await as(user, 'update public.premium_plans set price = 0, deleted = true');
    await as(user, 'update public.payment_settings set trainer_trial_days = 365');
  }
  const row = await one('select * from public.premium_plans where id = $1', [id]);
  assert.equal(Number(row.price), 2000);
  assert.equal(row.deleted, false);
  assert.equal((await one('select trainer_trial_days d from public.payment_settings')).d, 14);
  await denied(ADMIN, "update public.premium_plans set audience = 'FORMATEUR'");
});

test('la formule formateur est à part du Premium', async () => {
  const trainers = await plan('Formateur', 30, 5000, 'FORMATEUR');
  const candidates = await plan('Premium', 30, 2000, 'CANDIDAT');
  await denied(BOB, 'select public.request_premium($1)', [trainers]);
  // Une demande de chaque sorte à la fois.
  const first = await ask(ALICE, trainers);
  await ask(ALICE, candidates);
  await denied(ALICE, 'select public.request_premium($1)', [trainers], /déjà une demande/);
  // Une demande s'annule pour changer de formule, sauf si un paiement est noté.
  const cancel = 'select public.cancel_premium_request($1)';
  await denied(BOB, cancel, ['FORMATEUR'], /plus être annulée/);
  await as(ALICE, cancel, ['CANDIDAT']);
  await ask(ALICE, candidates);
  await as(ALICE, "select public.set_premium_reference('REF', 'FORMATEUR')");
  await denied(ALICE, cancel, ['FORMATEUR'], /plus être annulée/);
  await db.query("delete from public.premium_subscriptions where status = 'REFUSED'");
  const rows = (await db.query('select audience, user_name, payment_reference r from public.premium_subscriptions order by audience')).rows;
  assert.deepEqual(rows.map((r) => [r.audience, r.user_name, r.r ?? '']),
    [['CANDIDAT', 'Centre Alice', ''], ['FORMATEUR', 'Centre Alice', 'REF']]);
  await as(ADMIN, review, [first, true]);
  await as(ADMIN, "insert into public.shared_contents (key, kind, payload) values ('c', 'knowledge', $1)",
    [{ rubrique: 'R', title: 'T', content: 'C', is_premium: 1 }]);
  assert.equal((await as(ALICE, 'select * from public.premium_contents')).length, 0);
});

test('sans formule formateur, l\'espace reste gratuit ; ensuite vient l\'essai', async () => {
  assert.deepEqual(await access(ALICE), { locked: false, billed: false, trial_ends: null, paid_until: null });
  assert.equal(await access(BOB), null);
  assert.equal(await access(ADMIN), null);
  await plan('Premium', 30, 2000, 'CANDIDAT');
  assert.equal((await access(ALICE)).billed, false);
  const id = await plan('Formateur', 30, 5000, 'FORMATEUR');
  let now = await access(ALICE);
  assert.equal(now.locked, false);
  assert.equal(days(Date.now(), now.trial_ends), 14);
  await endTrial();
  assert.equal((await access(ALICE)).locked, true);
  // L'administrateur règle la durée ; un formateur validé hier est en essai.
  await as(ADMIN, 'update public.payment_settings set trainer_trial_days = 20');
  assert.equal((await access(ALICE)).locked, false);
  await as(ADMIN, 'update public.payment_settings set trainer_trial_days = 14');
  await db.query(`insert into public.trainer_applications (user_id, display_name, status, reviewed_at)
    values ($1, 'A', 'APPROVED', now() - interval '1 day')`, [ALICE]);
  now = await access(ALICE);
  assert.equal(now.locked, false);
  assert.equal(days(Date.now(), now.trial_ends), 13);
  await db.query('delete from public.trainer_applications');
  assert.equal((await access(ALICE)).locked, true);
  // Plus aucune formule proposée : plus de blocage.
  await as(ADMIN, 'update public.premium_plans set active = false where id = $1', [id]);
  assert.equal((await access(ALICE)).locked, false);
  // Proposée de nouveau : chacun retrouve un essai complet.
  await as(ADMIN, 'update public.premium_plans set active = true where id = $1', [id]);
  assert.equal(days(Date.now(), (await access(ALICE)).trial_ends), 14);
});

test('essai fini : le formateur lit tout, mais ne crée et ne publie plus', async () => {
  await as(ALICE, 'select public.save_my_trainer_card(\'{"city":"Bobo","listed":true}\')');
  const create = "select public.create_training_session('S', 'PRO', null, 0) id";
  const session = (await as(ALICE, create))[0].id;
  await as(ALICE, "select public.set_training_session_status($1, 'OPEN')", [session]);
  const { code } = await one('select code from public.training_sessions where id = $1', [session]);
  const enrol = 'select public.request_training_enrollment($1) id';
  const asked = (await as(BOB, enrol, [code]))[0].id;
  await as(ALICE, 'select public.review_training_enrollment($1, true, true)', [asked]);
  await as(ALICE, "insert into public.library_sections (name, trainer_id) values ('Cours', $1)", [ALICE]);
  await as(ALICE, "insert into public.announcements (title) values ('Annonce')");
  const link = (await as(BOB, 'select public.request_trainer_link($1) id', [ALICE]))[0].id;

  const formula = await plan('Formateur', 30, 5000, 'FORMATEUR');
  await endTrial();

  const writes = [
    [create],
    ["select public.set_training_session_status($1, 'ACTIVE')", [session]],
    ["insert into public.library_sections (name, trainer_id) values ('B', $1)", [ALICE]],
    ["insert into public.announcements (title) values ('B')"],
    ['select public.save_my_trainer_card(\'{"listed":true}\')'],
    [savePrices, ['[]']],
    ["select public.create_forum_post('Bonjour', null, $1)", [session]],
    ['select public.review_trainer_link($1, true)', [link]],
    [`insert into public.training_documents (id, session_id, title, kind, extension)
      values (gen_random_uuid(), $1, 'D', 'SUPPORT', 'pdf')`, [session]],
  ];
  for (const [sql, params] of writes) await denied(ALICE, sql, params, over);

  // Ses données et l'accès de ses candidats sont gardés.
  assert.equal((await as(ALICE, 'select * from public.training_sessions')).length, 1);
  assert.equal((await as(ALICE, 'select * from public.library_sections where trainer_id = $1', [ALICE])).length, 1);
  assert.equal((await as(ALICE, 'select * from public.announcements')).length, 1);
  assert.equal((await as(BOB, 'select access from public.training_enrollments'))[0].access, 'ACTIVE');
  await as(BOB, "select public.create_forum_post('Toujours là', null, $1)", [session]);

  // Sa fiche se lit encore, sans recevoir de demande.
  const card = 'select accepting from public.trainer_terms($1)';
  assert.equal((await as(BOB, card, [ALICE]))[0].accepting, false);
  await as(BOB, 'select public.end_trainer_link($1)', [link]);
  await denied(BOB, 'select public.request_trainer_link($1)', [ALICE], closed);
  await denied(ADMIN, 'select public.request_trainer_link($1)', [ALICE], closed);
  await db.query("update public.training_enrollments set status = 'CANCELLED', access = 'LOCKED'");
  await denied(BOB, enrol, [code], closed);

  // L'administrateur valide le paiement : tout se rouvre.
  await as(ADMIN, review, [await ask(ALICE, formula), true]);
  const now = await access(ALICE);
  assert.equal(now.locked, false);
  assert.equal(days(Date.now(), now.paid_until), 30);
  await as(ALICE, create);
  await as(BOB, enrol, [code]);
  assert.equal((await as(BOB, card, [ALICE]))[0].accepting, true);
  // L'administrateur n'est jamais bloqué.
  await db.query("update public.premium_subscriptions set expires_at = now() - interval '1 day'");
  assert.equal((await access(ALICE)).locked, true);
  await as(ADMIN, create);
});

test('payer pendant l\'essai garde les jours d\'essai', async () => {
  const id = await plan('Formateur', 30, 5000, 'FORMATEUR');
  await as(ADMIN, review, [await ask(ALICE, id), true]);
  assert.equal(days(Date.now(), (await access(ALICE)).paid_until), 44);
});

test('tarifs du formateur : à lui seul, lus avec ses conditions', async () => {
  const given = [{ name: ' Semaine ', days: 7, price: 1500, details: ' Cours du soir ', x: 1 },
    { name: 'Année', days: 365, price: 40000 }];
  await denied(BOB, savePrices, ['[]']);
  await as(ALICE, 'select public.save_my_trainer_card(\'{"listed":true}\')');
  await as(ALICE, savePrices, [JSON.stringify(given)]);
  const read = async (user) => (await as(user, 'select prices from public.trainer_terms($1)', [ALICE]))[0].prices;
  const shown = [{ name: 'Semaine', days: 7, price: 1500, details: 'Cours du soir' },
    { name: 'Année', days: 365, price: 40000, details: '' }];
  for (const user of [null, BOB, ALICE]) assert.deepEqual(await read(user), shown);
  // L'administrateur n'écrit que les siens.
  await as(ADMIN, savePrices, ['[]']);
  await as(ALICE, "select public.save_my_trainer_terms('C', '[]')");
  assert.deepEqual(await read(BOB), shown);
  await denied(ALICE, savePrices, [JSON.stringify(Array(13).fill(given[1]))], /12 tarifs/);
  await denied(ALICE, savePrices, [null], /12 tarifs/);
  for (const bad of [{ name: '' }, { days: 0 }, { days: 1.5 }, { days: '7' }, { price: -1 },
    { price: null }, { price: 10.5 }, { details: 'x'.repeat(301) }]) {
    await denied(ALICE, savePrices, [JSON.stringify([{ ...given[1], ...bad }])], /Vérifiez/);
  }
  await denied(ALICE, savePrices, ['["texte"]'], /Vérifiez/);
});
