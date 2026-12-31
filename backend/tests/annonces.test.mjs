import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';
import { ADMIN, ALICE, BOB, as, db, denied, one } from './base.mjs';

const add = "insert into public.announcements (title, body, link) values ($1, 'Texte', $2)";
const all = 'select * from public.announcements order by created_at, title';
const review = 'select public.review_announcement($1, $2)';

beforeEach(async () => {
  await db.query("update public.profiles set role = 'FORMATEUR', trainer_name = 'Centre Alice' where id = $1", [ALICE]);
});

test('une annonce attend la validation, puis tous la voient', async () => {
  await as(ALICE, add, ['Rentrée', 'https://centre.test']);
  const { id, status, author_name: author } = await one(all);
  assert.deepEqual([status, author], ['PENDING', 'Centre Alice']);
  assert.equal((await as(BOB, all)).length, 0);
  await denied(ALICE, review, [id, true]);
  await denied(ALICE, "update public.announcements set status = 'PUBLISHED'");
  await as(ADMIN, review, [id, true]);
  assert.equal((await as(BOB, all)).length, 1);
  assert.equal((await as(null, all)).length, 1);
  // Masquer ne demande pas de relecture, changer le texte si.
  await as(ALICE, 'update public.announcements set active = false');
  assert.equal((await as(BOB, all)).length, 0);
  await as(ALICE, 'update public.announcements set active = true');
  assert.equal((await as(BOB, all)).length, 1);
  await as(ALICE, "update public.announcements set link = 'https://autre.test'");
  assert.equal((await as(BOB, all)).length, 0);
});

test('un candidat n\'écrit pas, un formateur ne touche que les siennes', async () => {
  await denied(BOB, add, ['Spam', '']);
  await as(ADMIN, add, ['Officielle', '']);
  assert.equal((await one(all)).status, 'PUBLISHED');
  await as(ALICE, "update public.announcements set title = 'Pirate'");
  await as(ALICE, 'delete from public.announcements');
  assert.equal((await one(all)).title, 'Officielle');
});

test('lien dangereux refusé, et 20 annonces au plus', async () => {
  await denied(ALICE, add, ['Piège', 'javascript:alert(1)'], /check constraint/);
  for (let i = 0; i < 20; i++) await as(ALICE, add, [`Annonce ${i}`, '']);
  await denied(ALICE, add, ['De trop', ''], /déjà 20 annonces/);
});

test('retirer l\'accès d\'un formateur retire ses annonces', async () => {
  await as(ALICE, add, ['Rentrée', '']);
  await as(ADMIN, review, [(await one(all)).id, true]);
  await as(ADMIN, 'select public.revoke_trainer($1)', [ALICE]);
  assert.equal((await as(BOB, all)).length, 0);
});

test('l\'administrateur publie un programme', async () => {
  const program = "insert into public.shared_contents (key, kind, payload) values ('program-PRO-OFFICIER', 'program', '{}')";
  await denied(ALICE, program);
  await as(ADMIN, program);
  assert.equal((await as(null, 'select * from public.shared_contents')).length, 1);
});

test('sans compte, une seule fonction interne est accessible', async () => {
  const { rows } = await db.query(`select p.proname from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'private' and has_function_privilege('anon', p.oid, 'execute')`);
  assert.deepEqual(rows.map((r) => r.proname), ['is_staff']);
});
