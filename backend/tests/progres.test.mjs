import assert from 'node:assert/strict';
import { test } from 'node:test';
import { ALICE, BOB, as, db, denied, one } from './base.mjs';

const PHONE = '00000000-0000-0000-0000-000000000001';
const WEB = '00000000-0000-0000-0000-000000000002';
const sync = 'select public.sync_my_progress($1, $2) as others';
const total = (category_id, answered, correct) => ({ category_id, answered, correct });
const others = async (user, device, totals = []) =>
  (await as(user, sync, [device, JSON.stringify(totals)]))[0].others;

test('chaque appareil reçoit le total des autres, sans double compte', async () => {
  assert.deepEqual(await others(ALICE, PHONE, [total(1, 10, 5)]), []);
  await others(ALICE, PHONE, [total(1, 10, 5)]); // Renvoi du même total.
  assert.deepEqual(await others(ALICE, WEB, [total(1, 4, 4), total(2, 3, 1)]), [total(1, 10, 5)]);
  assert.deepEqual(await others(ALICE, PHONE, [total(1, 20, 12)]), [total(1, 4, 4), total(2, 3, 1)]);
  assert.deepEqual(await others(ALICE, WEB), [total(1, 20, 12)]);
});

test('les progrès restent privés', async () => {
  await others(ALICE, PHONE, [total(1, 10, 5)]);
  assert.deepEqual(await others(BOB, WEB), []);
  // Même appareil, autre compte : rien n'est mélangé.
  await others(BOB, PHONE, [total(1, 1, 0)]);
  assert.deepEqual(await others(ALICE, WEB), [total(1, 10, 5)]);
  await denied(ALICE, 'select * from public.user_progress');
  await denied(null, sync, [PHONE, '[]']);
});

test('un total impossible est refusé, et un compte supprimé ne laisse rien', async () => {
  await denied(ALICE, sync, [PHONE, JSON.stringify([total(1, 2, 3)])], /check constraint/);
  await denied(ALICE, sync, [PHONE, '{}'], /illisibles/);
  await others(ALICE, PHONE, [total(1, 10, 5)]);
  await db.query('delete from auth.users where id = $1', [ALICE]);
  assert.equal((await one('select count(*)::int as n from public.user_progress')).n, 0);
});
