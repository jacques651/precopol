import assert from 'node:assert/strict';
import { test } from 'node:test';
import { ALICE, BOB, as, db, denied, one } from './base.mjs';

const save = 'select public.save_my_study_log($1, $2) as version';
const read = 'select version, log from public.study_logs';
const send = async (user, seen, log) =>
  Number((await as(user, save, [seen, JSON.stringify(log)]))[0].version);

test('un envoi fait sur une ancienne version est refusé', async () => {
  assert.equal(await send(ALICE, 0, { n: 1 }), 1);
  assert.equal(await send(ALICE, 0, { n: 9 }), 0);
  assert.equal(await send(ALICE, 1, { n: 2 }), 2);
  assert.equal(await send(ALICE, 1, { n: 9 }), 0);
  assert.deepEqual((await as(ALICE, read))[0].log, { n: 2 });
});

test('le carnet est privé et part avec le compte', async () => {
  await send(ALICE, 0, { n: 1 });
  assert.equal((await as(BOB, read)).length, 0);
  assert.equal(await send(BOB, 1, { n: 9 }), 0);
  await denied(null, read);
  await denied(null, save, [0, '{}']);
  await denied(ALICE, "update public.study_logs set log = '{}'");
  await denied(ALICE, save, [1, '[]'], /check constraint/);
  await denied(ALICE, save, [1, JSON.stringify({ x: 'a'.repeat(400001) })], /check constraint/);
  await db.query('delete from auth.users where id = $1', [ALICE]);
  assert.equal(Number((await one('select count(*) as n from public.study_logs')).n), 0);
});
