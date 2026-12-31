import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';
import { ADMIN, ALICE, BOB, as, db, denied } from './base.mjs';

const take = 'select public.take_ai_request() as state';
const mine = 'select public.my_ai_allowance() as state';
const settings = (values) => as(ADMIN, `update public.ai_settings set ${values}`);

beforeEach(async () => {
  await db.query("update public.profiles set role = 'FORMATEUR' where id = $1", [ALICE]);
});

test("fermé au départ, puis ouvert par l'administrateur seul", async () => {
  await denied(BOB, take, [], /pas ouvert/);
  await as(BOB, 'update public.ai_settings set enabled = true');
  assert.equal((await as(BOB, mine))[0].state.enabled, false);
  assert.equal((await as(BOB, 'select * from public.ai_settings')).length, 0);
  await settings('enabled = true');
  await as(BOB, take);
  assert.deepEqual((await as(BOB, mine))[0].state, { enabled: true, used: 1, limit: 10, full: false });
  assert.equal((await as(ALICE, mine))[0].state.limit, 50);
  await denied(null, take);
  await denied(null, mine);
});

test('la limite par personne, puis le plafond général, arrêtent les demandes', async () => {
  await settings('enabled = true, candidate_limit = 2, daily_total = 3');
  await as(BOB, take);
  await as(BOB, take);
  await denied(BOB, take, [], /toutes vos questions/);
  await as(ALICE, take);
  await denied(ALICE, take, [], /limite du jour/);
  assert.equal((await as(BOB, 'select * from public.ai_usage')).length, 1);
  assert.equal((await as(ADMIN, 'select * from public.ai_usage')).length, 2);
  // Le compteur repart le lendemain.
  await db.query("update public.ai_usage set day = day - 1");
  await as(BOB, take);
});

test('personne ne change son compteur', async () => {
  await settings('enabled = true');
  await as(BOB, take);
  await denied(BOB, 'update public.ai_usage set requests = 0');
  await denied(BOB, 'delete from public.ai_usage');
});
