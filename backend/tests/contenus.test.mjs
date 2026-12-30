import assert from 'node:assert/strict';
import { test } from 'node:test';
import { ADMIN, ALICE, as, denied } from './base.mjs';

const publish = `insert into public.shared_contents (key, kind, payload, deleted)
  values ($1, 'question', $2, $3)
  on conflict (key) do update set key = excluded.key, kind = excluded.kind,
    payload = excluded.payload, deleted = excluded.deleted`;
const after = 'select * from public.shared_contents where version > $1 order by version';

test("seul l'administrateur publie, et tout le monde reçoit", async () => {
  await denied(ALICE, publish, ['q1', { a: 1 }, false]);
  await denied(null, publish, ['q1', { a: 1 }, false]);
  await as(ADMIN, publish, ['q1', { a: 1 }, false]);
  for (const reader of [null, ALICE]) {
    const rows = await as(reader, after, [0]);
    assert.deepEqual(rows.map((r) => [r.key, r.payload]), [['q1', { a: 1 }]]);
  }
});

test('un candidat ne peut ni modifier ni effacer un contenu', async () => {
  await as(ADMIN, publish, ['q1', { a: 1 }, false]);
  await as(ALICE, "update public.shared_contents set payload = '{}'");
  await denied(ALICE, 'delete from public.shared_contents');
  await denied(null, "update public.shared_contents set payload = '{}'");
  assert.deepEqual((await as(null, after, [0]))[0].payload, { a: 1 });
});

test('chaque changement reçoit une version plus récente', async () => {
  await as(ADMIN, publish, ['q1', { a: 1 }, false]);
  await as(ADMIN, publish, ['q2', { a: 2 }, false]);
  const last = (await as(null, after, [0])).at(-1).version;
  await as(ADMIN, publish, ['q1', { a: 3 }, true]);
  const rows = await as(null, after, [last]);
  assert.deepEqual(rows.map((r) => [r.key, r.deleted, r.payload]), [['q1', true, {}]]);
  await denied(ADMIN, 'update public.shared_contents set version = 1');
});
