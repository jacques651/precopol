import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';
import { ALICE, BOB, as, db, denied } from './base.mjs';

const CAROL = '00000000-0000-0000-0000-00000000000c';
const DOC = '00000000-0000-0000-0000-0000000000d1';
const insert = 'insert into public.training_documents (id, session_id, title, kind, extension) values ($1, $2, $3, $4, $5)';
const upload = 'insert into storage.objects (bucket_id, name) values ($1, $2)';
const docs = 'select * from public.training_documents';
const files = 'select * from storage.objects';
let session, path;

beforeEach(async () => {
  await db.query("insert into auth.users values ($1, 'c@test', '{}')", [CAROL]);
  await db.query("update public.profiles set role = 'FORMATEUR' where id in ($1, $2)", [ALICE, CAROL]);
  session = (await as(ALICE,
    "select public.create_training_session('Session', 'PRO', 'OFFICIER', 0) as id"))[0].id;
  await as(ALICE, "select public.set_training_session_status($1, 'OPEN')", [session]);
  path = `${session}/${DOC}.pdf`;
  await as(ALICE, upload, ['formations', path]);
  await as(ALICE, insert, [DOC, session, 'Sujet 1', 'SUJET', 'pdf']);
});

test("les documents s'ouvrent avec l'accès, pas avant", async () => {
  const { code } = (await db.query('select code from public.training_sessions')).rows[0];
  const [{ id }] = await as(BOB, 'select public.request_training_enrollment($1) as id', [code]);
  const seen = async (user) => [(await as(user, docs)).length, (await as(user, files)).length];
  assert.deepEqual(await seen(BOB), [0, 0]);
  await as(ALICE, 'select public.review_training_enrollment($1, true, false)', [id]);
  assert.deepEqual(await seen(BOB), [0, 0]);
  await as(ALICE, 'select public.set_training_access($1, true)', [id]);
  assert.deepEqual(await seen(BOB), [1, 1]);
  assert.deepEqual(await seen(CAROL), [0, 0]);
});

test('seul le formateur de la session ajoute ou supprime', async () => {
  for (const user of [BOB, CAROL]) {
    await denied(user, insert, [CAROL, session, 'Faux', 'SUJET', 'pdf']);
    await denied(user, upload, ['formations', `${session}/${CAROL}.pdf`]);
    await as(user, 'delete from public.training_documents');
    await as(user, 'delete from storage.objects');
  }
  await denied(null, docs);
  assert.equal((await as(ALICE, docs)).length, 1);
  assert.equal((await as(ALICE, files)).length, 1);
  await as(ALICE, 'delete from storage.objects');
  await as(ALICE, 'delete from public.training_documents');
  assert.equal((await as(ALICE, docs)).length, 0);
});

test('un chemin ou un type inattendu est refusé', async () => {
  for (const name of ['autre.pdf', `${session}/../x.pdf`, `x/${path}`]) {
    await denied(ALICE, upload, ['formations', name]);
  }
  await denied(ALICE, insert, [CAROL, session, 'Programme', 'SUJET', 'exe'], /check constraint/);
});
