import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';
import { ADMIN, ALICE, BOB, as, db, denied, one } from './base.mjs';

const publish = `insert into public.shared_contents (key, kind, payload) values ($1, $2, $3)
  on conflict (key) do update set kind = excluded.kind, payload = excluded.payload`;
const open = async (key) =>
  (await as(null, 'select payload from public.shared_contents where key = $1', [key]))[0].payload;
const reserved = (user) => as(user, 'select key, payload from public.premium_contents order by key');

async function subscribe(user, end = '1 day') {
  const plan = await one("insert into public.premium_plans (name, duration_days) values ('M', 30) returning id");
  await db.query(`insert into public.premium_subscriptions
    (user_id, plan_id, user_name, plan_name, duration_days, price, status, expires_at)
    values ($1, $2, 'x', 'M', 30, 0, 'ACTIVE', now() + $3::interval)`, [user, plan.id, end]);
}

// ALICE est formatrice, BOB est candidat.
beforeEach(() => db.query(
  "update public.profiles set role = 'FORMATEUR', trainer_name = 'Centre Alice' where id = $1", [ALICE]));

test('cours, fiches et questions : seul l\'abonné reçoit la partie réservée', async () => {
  const items = {
    cours: ['knowledge', { rubrique: 'R', title: 'T' }, { content: 'C' }],
    fiche: ['flashcard', { category_id: 1, title: 'T' }, { content: 'C' }],
    quiz: ['question', { category_id: 1 },
      { question_text: 'Q', explanation: 'E', options: [{ text: 'A', correct: true }] }],
  };
  for (const [key, [kind, shown, hidden]] of Object.entries(items)) {
    await as(ADMIN, publish, [key, kind, { ...shown, ...hidden }]);
    assert.deepEqual(await open(key), { ...shown, ...hidden }, 'rien n\'est Premium par défaut');
    // Deux envois : le second ne doit pas effacer la partie réservée.
    for (let i = 0; i < 2; i++) {
      await as(ADMIN, publish, [key, kind, { ...shown, ...hidden, is_premium: 1 }]);
    }
    assert.deepEqual(await open(key), { ...shown, is_premium: 1 });
  }
  const full = Object.entries(items).map(([key, [, , payload]]) => ({ key, payload }));
  assert.deepEqual(await reserved(BOB), []);
  assert.deepEqual(await reserved(ALICE), []);
  assert.deepEqual(await reserved(ADMIN), full);
  await subscribe(BOB, '-1 day');
  assert.deepEqual(await reserved(BOB), []);
  await subscribe(BOB);
  assert.deepEqual(await reserved(BOB), full);
  await as(ADMIN, publish, ['cours', 'knowledge', { title: 'T', content: 'C' }]);
  assert.equal((await open('cours')).content, 'C');
});

test('un fichier Premium de la médiathèque : titre visible, contenu réservé', async () => {
  const id = '00000000-0000-0000-0000-000000000011';
  const mark = 'select public.set_library_premium($1, $2)';
  const files = async (user) => [
    (await as(user, 'select id from public.library_files')).length,
    (await as(user, 'select id from storage.objects')).length];
  const section = (await one("select id from public.library_sections where name = 'Lois'")).id;
  await as(ADMIN, "select public.add_library_file($1, $2, 'Loi', 'pdf', 1000)", [id, section]);
  await as(ADMIN, mark, [id, true]);
  await as(ADMIN, "insert into storage.objects (bucket_id, name, metadata) values ('mediatheque', $1, '{\"size\":1000}')", [`${id}.pdf`]);
  await as(ADMIN, 'select public.confirm_library_file($1)', [id]);
  for (const user of [ALICE, BOB]) {
    assert.deepEqual(await files(user), [1, 0]);
    await denied(user, mark, [id, false]);
    await denied(user, 'update public.library_files set is_premium = false');
  }
  assert.deepEqual(await files(ADMIN), [1, 1]);
  await subscribe(BOB);
  assert.deepEqual(await files(BOB), [1, 1]);
  await as(ADMIN, mark, [id, false]);
  assert.deepEqual(await files(ALICE), [1, 1]);
});

test('l\'administrateur ne réserve pas un fichier de formateur', async () => {
  const id = '00000000-0000-0000-0000-000000000012';
  const section = (await as(ALICE, "insert into public.library_sections (name, trainer_id) values ('Lois', $1) returning id", [ALICE]))[0].id;
  await as(ALICE, "select public.add_library_file($1, $2, 'Loi', 'pdf', 1000)", [id, section]);
  await denied(ADMIN, 'select public.set_library_premium($1, true)', [id], /n'est plus dans/);
  await denied(ALICE, 'select public.set_library_premium($1, true)', [id]);
});

const save = 'select public.save_my_trainer_terms($1, $2)';
const methods = [{ name: ' Orange Money ', number: '70 00 00 00', holder: 'Alice', secret: 'x' }];
const clean = [{ name: 'Orange Money', number: '70 00 00 00', holder: 'Alice' }];

test('conditions du formateur : lues avant la demande, avec un compte', async () => {
  const of = (user, trainer) => as(user, 'select * from public.trainer_terms($1)', [trainer]);
  await as(ALICE, save, [' Payer avant le 5 ', JSON.stringify(methods)]);
  assert.equal((await of(ALICE, ALICE)).length, 1);
  assert.equal((await of(BOB, ALICE)).length, 0, 'fiche non publiée');
  await as(ALICE, 'select public.save_my_trainer_card(\'{"city":"Bobo","listed":true}\')');
  // Le numéro et son titulaire n'arrivent qu'après l'acceptation.
  const shown = { trainer_id: ALICE, name: 'Centre Alice', conditions: 'Payer avant le 5', prices: [], accepting: true };
  const names = { ...shown, payment_methods: [{ name: 'Orange Money' }], numbers_shown: false };
  for (const user of [null, BOB, ADMIN]) assert.deepEqual(await of(user, ALICE), [names]);
  const link = (await as(BOB, 'select public.request_trainer_link($1) id', [ALICE]))[0].id;
  assert.deepEqual(await of(BOB, ALICE), [names]);
  await as(ALICE, 'select public.review_trainer_link($1, true)', [link]);
  assert.deepEqual(await of(BOB, ALICE), [{ ...shown, payment_methods: clean, numbers_shown: true }]);
  await as(ALICE, 'select public.end_trainer_link($1)', [link]);
  assert.deepEqual(await of(BOB, ALICE), [names]);
  assert.equal((await of(ALICE, BOB)).length, 0, 'un candidat n\'a pas de conditions');
  // L'accès retiré emporte les conditions.
  await db.query("update public.profiles set role = 'CANDIDAT' where id = $1", [ALICE]);
  assert.equal((await of(BOB, ALICE)).length, 0);
  assert.equal((await one('select count(*)::int n from public.trainer_cards')).n, 0);
});

test('conditions lues depuis une formation annoncée ou suivie', async () => {
  const of = (user, session) => as(user, 'select name, conditions, numbers_shown as numbers from public.trainer_terms(target_session => $1)', [session]);
  await as(ALICE, save, ['C', JSON.stringify(methods)]);
  const session = (await as(ALICE, "select public.create_training_session('S', 'PRO', null, 0) id"))[0].id;
  assert.equal((await of(BOB, session)).length, 0);
  await db.query("update public.training_sessions set listed = true, status = 'OPEN' where id = $1", [session]);
  assert.deepEqual(await of(BOB, session), [{ name: 'Centre Alice', conditions: 'C', numbers: false }]);
  const { code } = await one('select code from public.training_sessions where id = $1', [session]);
  const asked = (await as(BOB, 'select public.request_training_enrollment($1) id', [code]))[0].id;
  await db.query("update public.training_sessions set listed = false where id = $1", [session]);
  assert.equal((await of(BOB, session))[0].numbers, false);
  await as(ALICE, 'select public.review_training_enrollment($1, true, false)', [asked]);
  assert.equal((await of(BOB, session))[0].numbers, true);
  assert.equal((await of(ADMIN, session)).length, 0);
});

test('conditions mal remplies ou écrites par un candidat : refusées', async () => {
  await denied(BOB, save, ['C', '[]']);
  await denied(ALICE, save, ['x'.repeat(1501), '[]'], /1 500/);
  await denied(ALICE, save, ['', JSON.stringify(Array(7).fill(clean[0]))], /6 moyens/);
  await denied(ALICE, save, ['', '{}'], /6 moyens/);
  for (const bad of [{ name: ' ' }, { name: 'x'.repeat(41) }, { name: 'OM', number: '1'.repeat(41) }, 'texte']) {
    await denied(ALICE, save, ['', JSON.stringify([bad])], /Vérifiez/);
  }
});

test('questions : réservées aux abonnés, lues par leur auteur et l\'administrateur', async () => {
  const ask = "select public.ask_admin(' Titre ', $1) id";
  const reply = 'select public.answer_admin_question($1, $2)';
  const read = (user) => as(user, 'select title, question, answer, seen from public.admin_questions order by asked_at');
  await denied(null, ask, ['Q']);
  await denied(BOB, ask, ['Q'], /abonnés Premium/);
  await subscribe(BOB);
  await denied(BOB, ask, [' '], /1 000/);
  await denied(BOB, "select public.ask_admin('', 'Q')", [], /titre/);
  const id = (await as(BOB, ask, [' Ma question ']))[0].id;
  assert.equal((await read(ADMIN)).length, 1);
  assert.equal((await read(ALICE)).length, 0);
  await denied(BOB, reply, [id, 'R']);
  await denied(BOB, "update public.admin_questions set answer = 'x'");
  await denied(ADMIN, reply, [id, ' '], /3 000/);
  await as(ADMIN, reply, [id, ' Réponse ']);
  assert.deepEqual(await read(BOB), [{ title: 'Titre', question: 'Ma question', answer: 'Réponse', seen: false }]);
  await as(BOB, 'select public.see_admin_answers()');
  assert.equal((await read(BOB))[0].seen, true);
  // Une question répondue reste ; l'abonnement fini, elle se lit encore.
  await as(BOB, 'delete from public.admin_questions');
  await db.query("update public.premium_subscriptions set expires_at = now() - interval '1 day'");
  assert.equal((await read(BOB)).length, 1);
  await denied(BOB, ask, ['Encore'], /abonnés Premium/);
  await as(ADMIN, 'delete from public.admin_questions');
  assert.equal((await read(ADMIN)).length, 0);
});

test('cinq questions sans réponse au plus', async () => {
  await subscribe(BOB);
  for (let i = 0; i < 5; i++) await as(BOB, "select public.ask_admin('T', $1)", [`Q${i}`]);
  await denied(BOB, "select public.ask_admin('T', $1)", ['Q5'], /5 questions/);
  await as(BOB, "delete from public.admin_questions where question = 'Q0'");
  await as(BOB, "select public.ask_admin('T', $1)", ['Q5']);
});

test('Premium payé hors de l\'application : numéros affichés, référence, validation', async () => {
  const info = 'select public.save_premium_payment_info($1, $2)';
  await denied(BOB, info, ['', '[]']);
  await denied(ADMIN, info, ['x'.repeat(501), '[]'], /500/);
  await as(ADMIN, info, [' Envoyez, puis notez la référence ', JSON.stringify(methods)]);
  assert.deepEqual(await as(BOB, 'select instructions, payment_methods, enabled from public.payment_settings'),
    [{ instructions: 'Envoyez, puis notez la référence', payment_methods: clean, enabled: false }]);
  await denied(null, 'select * from public.payment_settings');

  const note = 'select public.set_premium_reference($1)';
  await denied(BOB, note, ['MP1'], /pas de demande/);
  const plan = (await as(ADMIN, "insert into public.premium_plans (name, duration_days, price) values ('M', 30, 2000) returning id"))[0].id;
  const asked = (await as(BOB, 'select public.request_premium($1) id', [plan]))[0].id;
  await denied(BOB, note, [' '], /80/);
  await denied(BOB, "update public.premium_subscriptions set status = 'ACTIVE'");
  await as(BOB, note, [' MP123 ']);
  assert.equal((await as(ADMIN, 'select payment_reference r from public.premium_subscriptions'))[0].r, 'MP123');
  assert.equal((await as(ALICE, 'select 1 from public.premium_subscriptions')).length, 0);
  await denied(BOB, 'select public.review_premium_request($1, true)', [asked]);
  await as(ADMIN, 'select public.review_premium_request($1, true)', [asked]);
  await as(BOB, "select public.ask_admin('T', 'Q')");
  await denied(BOB, note, ['autre'], /pas de demande/);
});

test('les formations ouvertes indiquent leur formateur, avec un compte', async () => {
  const session = (await as(ALICE, "select public.create_training_session('S', 'PRO', null, 5000) id"))[0].id;
  await db.query("update public.training_sessions set listed = true, status = 'OPEN' where id = $1", [session]);
  const list = 'select id, trainer_id from public.open_training_sessions()';
  assert.deepEqual(await as(BOB, list), [{ id: session, trainer_id: ALICE }]);
  await denied(null, list);
});
