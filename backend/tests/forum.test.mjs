import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';
import { ADMIN, ALICE, BOB, as, db, denied, one } from './base.mjs';

const CAROL = '00000000-0000-0000-0000-00000000000c';
const post = 'select public.create_forum_post($1, $2, $3, $4) as id';
const remove = 'select public.delete_forum_post($1)';
const report = 'select public.report_forum_post($1)';
const keep = 'select public.keep_forum_post($1)';
const posts = 'select * from public.forum_posts order by created_at';
const reported = async (user) =>
  (await as(user, 'select public.reported_forum_posts() as list'))[0].list;
const write = async (user, body, { title, session, parent } = {}) =>
  (await as(user, post, [body, title, session, parent]))[0].id;

let session;

// Alice est formatrice de la session, Bob y est inscrit, Carol non.
beforeEach(async () => {
  await db.query("insert into auth.users values ($1, 'c@test', '{\"name\":\"Carol\"}')", [CAROL]);
  await db.query("update public.profiles set role = 'FORMATEUR', trainer_name = 'Centre Alice' where id = $1", [ALICE]);
  session = (await one(`insert into public.training_sessions
    (trainer_id, code, name, concours_type, status)
    values ($1, 'FORM-TEST-TEST', 'Session', 'PRO', 'OPEN') returning id`, [ALICE])).id;
  await db.query(`insert into public.training_enrollments
    (session_id, candidate_id, candidate_name, status, access)
    values ($1, $2, 'Bob', 'APPROVED', 'ACTIVE')`, [session, BOB]);
});

test('le forum général est ouvert aux comptes, sous leur vrai nom', async () => {
  const topic = await write(CAROL, ' Bonjour ', { title: ' Question ' });
  await write(ALICE, 'Réponse', { parent: topic });
  const rows = await as(BOB, posts);
  assert.deepEqual(rows.map((r) => [r.author_name, r.title, r.body]).sort(),
    [['Carol', 'Question', 'Bonjour'], ['Centre Alice', null, 'Réponse']]);
  await denied(null, posts);
  await denied(null, post, ['Bonjour', 'Titre', null, null]);
  await denied(BOB, 'insert into public.forum_posts (author_id, author_name, author_role, title, body) values ($1, $2, $3, $4, $5)',
    [ALICE, 'Alice', 'ADMIN', 'Faux', 'Faux']);
});

test('le forum de session est réservé à ses membres', async () => {
  await write(BOB, 'Bonjour', { session });
  await write(ALICE, 'Bienvenue', { session });
  assert.equal((await as(BOB, posts)).length, 2);
  assert.equal((await as(CAROL, posts)).length, 0);
  await denied(CAROL, post, ['Bonjour', null, session, null]);
  await db.query("update public.training_enrollments set access = 'READ_ONLY'");
  assert.equal((await as(BOB, posts)).length, 2);
  await denied(BOB, post, ['Encore', null, session, null]);
  await db.query("update public.training_enrollments set access = 'LOCKED'");
  assert.equal((await as(BOB, posts)).length, 0);
});

test('seuls l\'auteur et les modérateurs suppriment', async () => {
  const topic = await write(BOB, 'Bonjour', { title: 'Sujet' });
  await write(CAROL, 'Réponse', { parent: topic });
  await denied(CAROL, remove, [topic]);
  await denied(ALICE, remove, [topic]); // Formatrice, mais pas ici.
  await as(BOB, remove, [topic]);
  assert.equal((await as(ADMIN, posts)).length, 0); // Réponses comprises.
  const message = await write(BOB, 'Bonjour', { session });
  await as(ALICE, remove, [message]);
  assert.equal((await as(ADMIN, posts)).length, 0);
});

test('un signalement arrive au bon modérateur, une seule fois par personne', async () => {
  const topic = await write(BOB, 'Insulte', { title: 'Sujet' });
  const message = await write(BOB, 'Insulte', { session });
  await as(CAROL, report, [topic]);
  await as(CAROL, report, [topic]);
  await as(ALICE, report, [topic]);
  await denied(CAROL, report, [message], /supprimé/); // Elle ne le voit pas.
  await as(ALICE, report, [message]);
  assert.deepEqual((await reported(ADMIN)).map((r) => [r.id, r.reports, r.session_name]),
    [[topic, 2, null], [message, 1, 'Session']]);
  assert.deepEqual((await reported(ALICE)).map((r) => r.id), [message]);
  assert.deepEqual(await reported(BOB), []);
  await denied(ALICE, 'select * from public.forum_reports');
  await denied(ALICE, keep, [topic]);
  await as(ADMIN, keep, [topic]);
  assert.deepEqual((await reported(ADMIN)).map((r) => r.id), [message]);
  assert.equal((await as(BOB, posts)).length, 2);
});

test('les messages vides, trop longs ou en rafale sont refusés', async () => {
  await denied(BOB, post, ['  ', 'Titre', null, null], /1 à 4000/);
  await denied(BOB, post, ['a'.repeat(4001), 'Titre', null, null], /1 à 4000/);
  await denied(BOB, post, ['Bonjour', ' ', null, null], /titre/);
  const topic = await write(CAROL, 'Bonjour', { title: 'Sujet' });
  const reply = await write(CAROL, 'Réponse', { parent: topic });
  await denied(BOB, post, ['Bonjour', null, null, reply], /supprimé/);
  for (let i = 0; i < 10; i++) await write(BOB, `Message ${i}`, { parent: topic });
  await denied(BOB, post, ['Encore', null, null, topic], /Trop de messages/);
});
