import assert from 'node:assert/strict';
import { test } from 'node:test';
import { ADMIN, ALICE, BOB, as, db, denied, one } from './base.mjs';

const CAROL = '00000000-0000-0000-0000-00000000000c';
const DAVE = '00000000-0000-0000-0000-00000000000d';
const read = async () => (await as(ADMIN, 'select public.admin_dashboard() d'))[0].d;
const person = (id, name) => db.query(
  'insert into auth.users values ($1, $2, $3)', [id, `${id}@test`, { name }]);
/** Abonnement validé à la date SQL [reviewed], qui finit à la date SQL [ends]. */
const subscribe = async (user, price, reviewed, ends, audience = 'CANDIDAT', reviewer = ADMIN) => {
  const plan = await one(`insert into public.premium_plans (name, duration_days, price, audience)
    values ('Mois', 30, $1, $2) returning id`, [price, audience]);
  return (await one(`insert into public.premium_subscriptions (user_id, plan_id, user_name, plan_name,
      duration_days, price, audience, status, requested_at, reviewed_at, reviewed_by, starts_at, expires_at)
    values ($1, $2, 'Nom', 'Mois', 30, $3, $4, 'ACTIVE', ${reviewed}, ${reviewed}, $5, ${reviewed}, ${ends})
    returning id`, [user, plan.id, price, audience, reviewer])).id;
};
const week = "date_trunc('week', now(), 'UTC')";
const month = "date_trunc('month', now(), 'UTC')";

test('réservé à l\'administrateur', async () => {
  await db.query("update public.profiles set role = 'FORMATEUR' where id = $1", [ALICE]);
  for (const user of [ALICE, BOB, null]) {
    await denied(user, 'select public.admin_dashboard()');
  }
  await denied(ADMIN, 'select private.is_test_subscription($1)', [BOB]);
});

test('une plateforme vide donne des zéros', async () => {
  await db.query('delete from auth.users where id <> $1', [ADMIN]);
  const d = await read();
  assert.deepEqual([d.candidates, d.candidates_week, d.trainers, d.trainers_month,
    d.subscribers, d.subscribers_ending, d.revenue_month], [0, 0, 0, 0, 0, 0, 0]);
  assert.equal(d.weeks.length, 8);
  assert.ok(d.weeks.every((w) => w.signups === 0 && w.revenue === 0));
  assert.deepEqual(d.activity, []);
});

test('les comptes et les inscriptions par semaine', async () => {
  await person(CAROL, 'Carol');
  await person(DAVE, 'Dave');
  await db.exec(`
    update public.profiles set created_at = ${week} where id = '${BOB}';
    update public.profiles set created_at = ${week} - interval '1 second' where id = '${CAROL}';
    update public.profiles set created_at = ${week} - interval '49 days 1 second' where id = '${DAVE}';
    update public.profiles set created_at = ${week}, role = 'FORMATEUR' where id = '${ALICE}'`);
  const d = await read();
  assert.deepEqual([d.candidates, d.candidates_week, d.trainers], [3, 1, 1]);
  // Dave est arrivé avant les 8 semaines, et l'administrateur ne compte pas.
  assert.deepEqual(d.weeks.map((w) => w.signups), [0, 0, 0, 0, 0, 0, 1, 2]);
  const starts = d.weeks.map((w) => new Date(`${w.start}T00:00:00Z`));
  assert.ok(starts.every((s) => s.getUTCDay() === 1));
  assert.ok(starts.every((s, i) => i === 0 || s - starts[i - 1] === 7 * 864e5));
});

test('les formateurs acceptés ce mois-ci et toujours valides', async () => {
  const apply = `insert into public.trainer_applications (user_id, display_name) values ($1, 'Centre') returning id`;
  const accept = 'select public.review_trainer_application($1, true)';
  for (const user of [ALICE, BOB]) await as(ADMIN, accept, [(await one(apply, [user])).id]);
  assert.equal((await read()).trainers_month, 2);
  await as(ADMIN, 'select public.revoke_trainer($1)', [BOB]);
  assert.equal((await read()).trainers_month, 1);
  await db.exec(`update public.trainer_applications set reviewed_at = ${month} - interval '1 second'`);
  assert.equal((await read()).trainers_month, 0);
});

test('les abonnés sont comptés une fois, à leur dernière échéance', async () => {
  await person(CAROL, 'Carol');
  await person(DAVE, 'Dave');
  // BOB a renouvelé, CAROL finit bientôt, DAVE a fini, ALICE paie son espace.
  await subscribe(BOB, 2000, 'now()', "now() + interval '3 days'");
  await subscribe(BOB, 2000, 'now()', "now() + interval '33 days'");
  await subscribe(CAROL, 2000, 'now()', "now() + interval '6 days'");
  await subscribe(DAVE, 2000, "now() - interval '40 days'", "now() - interval '10 days'");
  await subscribe(ALICE, 5000, 'now()', "now() + interval '2 days'", 'FORMATEUR');
  const d = await read();
  assert.deepEqual([d.subscribers, d.subscribers_ending], [2, 1]);
});

test('les recettes comptent les deux publics, sans les essais de paiement', async () => {
  const later = "now() + interval '30 days'";
  await db.exec("update public.profiles set created_at = now() - interval '90 days'");
  await subscribe(BOB, 2000, 'now()', later);
  await subscribe(ALICE, 5000, 'now()', later, 'FORMATEUR');
  await subscribe(BOB, 700, `${month} - interval '1 second'`, later);
  const online = await subscribe(BOB, 900, 'now()', later, 'CANDIDAT', null);
  await db.query(`insert into public.premium_payments
    (subscription_id, user_id, user_name, plan_name, amount, status)
    values ($1, $2, 'Bob', 'Mois', 900, 'PAID')`, [online, BOB]);
  let d = await read();
  assert.equal(d.revenue_month, 7000);
  const expected = (await one(`select 7000 + case when ${month} - interval '1 second' >= ${week}
    then 700 else 0 end as total`)).total;
  assert.equal(d.weeks.at(-1).revenue, expected);
  assert.equal(d.activity.filter((e) => e.kind === 'premium_validated').length, 3);
  // Validé à la main après l'essai, ou payé pour de vrai : il compte.
  await db.query('update public.premium_subscriptions set reviewed_by = $1 where id = $2', [ADMIN, online]);
  assert.equal((await read()).revenue_month, 7900);
  await db.query('update public.premium_subscriptions set reviewed_by = null where id = $1', [online]);
  await db.query('update public.premium_payments set test = false');
  assert.equal((await read()).revenue_month, 7900);
});

test('les 8 derniers événements, du plus récent au plus ancien', async () => {
  const ago = (n) => `now() - interval '${n} minutes'`;
  await db.exec(`update public.profiles set created_at = ${ago(60)}`);
  await db.exec(`insert into public.trainer_applications (user_id, display_name, requested_at)
    values ('${ALICE}', 'Centre', ${ago(5)})`);
  await subscribe(BOB, 2000, ago(4), "now() + interval '30 days'");
  await db.exec(`insert into public.admin_questions (user_id, user_name, title, question, asked_at)
    values ('${BOB}', 'Bob', 'Garde à vue', '?', ${ago(3)})`);
  const common = (await one('select id from public.library_sections where trainer_id is null limit 1')).id;
  const own = (await one(`insert into public.library_sections (name, trainer_id)
    values ('À moi', $1) returning id`, [ALICE])).id;
  const file = `insert into public.library_files (id, section_id, title, extension, size_bytes, owner_id, ready, created_at)
    values (gen_random_uuid(), $1, $2, 'pdf', 10, $3, $4, ${ago(2)})`;
  await db.query(file, [common, 'Proposé', BOB, true]);
  // Ni un envoi inachevé, ni un ajout de l'administrateur, ni un fichier de formateur.
  await db.query(file, [common, 'Inachevé', BOB, false]);
  await db.query(file, [common, 'Ajouté', ADMIN, true]);
  await db.query(file, [own, 'Privé', ALICE, true]);
  const { activity } = await read();
  assert.deepEqual(activity.slice(0, 5).map((e) => [e.kind, e.detail]),
    [['library_proposal', 'Proposé'], ['question', 'Garde à vue'], ['premium_validated', 'Mois'],
      ['premium_request', 'Mois'], ['trainer_request', '']]);
  assert.deepEqual(activity.map((e) => e.kind).sort(), ['library_proposal', 'premium_request',
    'premium_validated', 'question', 'signup', 'signup', 'trainer_request']);
  assert.deepEqual(Object.keys(activity[0]).sort(), ['at', 'detail', 'kind', 'name']);
  await db.exec(`insert into public.admin_questions (user_id, user_name, title, question)
    select '${BOB}', 'Bob', 'Q' || n, '?' from generate_series(1, 9) n`);
  const last = (await read()).activity;
  assert.equal(last.length, 8);
  assert.ok(last.every((e) => e.kind === 'question'));
});
