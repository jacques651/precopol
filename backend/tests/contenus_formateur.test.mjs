import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';
import { ADMIN, ALICE, BOB, as, db, denied, one } from './base.mjs';

const CAROL = '00000000-0000-0000-0000-00000000000c';
const newSection = `insert into public.library_sections (name, trainer_id, space)
  values ($1, $2, $3) returning id`;
const newFolder = 'insert into public.library_folders (section_id, name) values ($1, $2) returning id';
const newItem = `insert into public.library_items (section_id, folder_id, space, title, body)
  values ($1, $2, $3, $4, $5) returning id`;
const id = async (user, sql, params) => (await as(user, sql, params))[0].id;
const count = async (user) => (await as(user, 'select id from public.library_items')).length;
const over = /essai ou votre abonnement est terminé/;
let courses, questions, folder, item;

// ALICE est formatrice, CAROL aussi, BOB est candidat.
beforeEach(async () => {
  await db.query("insert into auth.users values ($1, 'c@test', '{}')", [CAROL]);
  await db.query("update public.profiles set role = 'FORMATEUR' where id in ($1, $2)", [ALICE, CAROL]);
  courses = await id(ALICE, newSection, ['Droit pénal', ALICE, 'COURSES']);
  questions = await id(ALICE, newSection, ['Droit pénal', ALICE, 'QUESTIONS']);
  folder = await id(ALICE, newFolder, [courses, 'Procédure']);
  item = await id(ALICE, newItem, [courses, folder, 'COURSES', 'La garde à vue', { text: 'Durée' }]);
});
const accept = () => db.query(
  "insert into public.trainer_links (trainer_id, candidate_id, status) values ($1, $2, 'ACCEPTED')", [ALICE, BOB]);

test('le formateur crée, modifie, déplace et supprime ses contenus', async () => {
  await as(ALICE, "update public.library_items set title = 'Garde à vue', body = '{\"text\":\"48 h\"}'");
  const row = await one('select * from public.library_items where id = $1', [item]);
  assert.deepEqual([row.title, row.body.text], ['Garde à vue', '48 h']);
  assert.ok(row.size_bytes > 0);
  const second = await id(ALICE, newSection, ['Police', ALICE, 'COURSES']);
  // Le contenu seul, puis le dossier avec ce qu'il contient.
  await as(ALICE, 'update public.library_items set section_id = $1, folder_id = null', [second]);
  await as(ALICE, 'update public.library_items set section_id = $1, folder_id = $2', [courses, folder]);
  await as(ALICE, 'update public.library_folders set section_id = $1', [second]);
  assert.equal((await one('select section_id from public.library_items')).section_id, second);
  await denied(ALICE, 'delete from public.library_folders', [], /foreign key/);
  await denied(ALICE, 'delete from public.library_sections where id = $1', [second], /foreign key/);
  await as(ALICE, 'delete from public.library_items');
  await as(ALICE, 'delete from public.library_folders');
  await as(ALICE, 'delete from public.library_sections');
  assert.equal(await count(ALICE), 0);
});

test('un contenu reste avec ceux de sa sorte', async () => {
  await denied(ALICE, newItem, [courses, null, 'QUESTIONS', 'Q', {}], /foreign key/);
  await denied(ALICE, 'update public.library_items set section_id = $1, folder_id = null', [questions], /foreign key/);
  await denied(ALICE, 'update public.library_folders set section_id = $1', [questions], /foreign key/);
  await denied(ALICE, newSection, ['droit PÉNAL', ALICE, 'COURSES'], /duplicate key/);
  const files = await id(ALICE, newSection, ['Droit pénal', ALICE, 'FILES']);
  await denied(ALICE, newItem, [files, null, 'FILES', 'F', {}], /check constraint/);
});

test('ses candidats acceptés lisent sans rien changer', async () => {
  assert.equal(await count(BOB), 0);
  await accept();
  assert.equal(await count(BOB), 1);
  await as(BOB, "update public.library_items set title = 'x'");
  await as(BOB, 'delete from public.library_items');
  await as(BOB, 'update public.library_folders set section_id = section_id, name = $1', ['x']);
  await denied(BOB, newItem, [courses, null, 'COURSES', 'x', {}]);
  assert.equal((await one('select title from public.library_items')).title, 'La garde à vue');
  assert.equal((await one('select name from public.library_folders')).name, 'Procédure');
  await db.query("update public.trainer_links set status = 'REFUSED'");
  assert.equal(await count(BOB), 0);
});

test('personne d\'autre ne les voit, même l\'administrateur', async () => {
  for (const user of [ADMIN, CAROL, BOB]) {
    assert.equal(await count(user), 0);
    assert.equal((await as(user, "select * from public.library_sections where space <> 'FILES'")).length, 0);
    await as(user, 'delete from public.library_items');
    await denied(user, newItem, [courses, null, 'COURSES', 'x', {}]);
    await denied(user, newSection, ['x', ALICE, 'COURSES']);
  }
  await denied(null, 'select * from public.library_items');
  await denied(ADMIN, newSection, ['x', null, 'COURSES'], /check constraint/);
  // Chez soi, sans pouvoir pousser chez une autre personne.
  const hers = await id(CAROL, newSection, ['Cours', CAROL, 'COURSES']);
  await denied(ALICE, 'update public.library_items set section_id = $1, folder_id = null', [hers]);
  await denied(ALICE, 'update public.library_folders set section_id = $1', [hers]);
  assert.ok(await one('select id from public.library_items where id = $1', [item]));
});

test('taille et état sont tenus par le serveur', async () => {
  await denied(ALICE, 'update public.library_items set size_bytes = 0');
  await denied(ALICE, "update public.library_items set space = 'CARDS'");
  await denied(ALICE, newItem, [courses, null, 'COURSES', 'Long', { text: 'a'.repeat(200001) }], /trop long/);
  await denied(ALICE, newItem, [courses, null, 'COURSES', ' ', {}], /check constraint/);
  await db.query('alter table public.library_items disable trigger user');
  await db.query(`insert into public.library_items (section_id, space, title)
    select $1, 'COURSES', 'n' || n from generate_series(1, 2999) n`, [courses]);
  await db.query('alter table public.library_items enable trigger user');
  await denied(ALICE, newItem, [courses, null, 'COURSES', 'De trop', {}], /atteignent la limite/);
  await as(ALICE, "update public.library_items set title = 'Corrigé' where id = $1", [item]);
});

test('espace fermé : lecture et suppression seulement', async () => {
  await accept();
  await as(ADMIN, `insert into public.premium_plans (name, duration_days, price, audience)
    values ('Mois', 30, 5000, 'FORMATEUR')`);
  await db.query("update public.payment_settings set trainer_billing_since = now() - interval '15 days'");
  await denied(ALICE, newItem, [courses, null, 'COURSES', 'x', {}], over);
  await denied(ALICE, "update public.library_items set title = 'x'", [], over);
  await denied(ALICE, newSection, ['x', ALICE, 'CARDS'], over);
  assert.deepEqual([await count(ALICE), await count(BOB)], [1, 1]);
  await as(ALICE, 'delete from public.library_items');
  assert.equal(await count(ALICE), 0);
});

test('le compte effacé du formateur emporte ses contenus', async () => {
  await db.query('delete from auth.users where id = $1', [ALICE]);
  assert.equal((await one('select count(*)::int n from public.library_items')).n, 0);
  assert.equal((await one('select count(*)::int n from public.library_sections where trainer_id is not null')).n, 0);
});
