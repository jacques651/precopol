import assert from 'node:assert/strict';
import { test } from 'node:test';
import { ADMIN, ALICE, BOB, as, db, denied, one } from './base.mjs';

const publish = `insert into public.shared_contents (key, kind, payload, deleted)
  values ($1, $2, $3, $4)
  on conflict (key) do update set key = excluded.key, kind = excluded.kind,
    payload = excluded.payload, deleted = excluded.deleted`;
const open = async (key) =>
  (await as(null, 'select payload from public.shared_contents where key = $1', [key]))[0].payload;
const reserved = (user) => as(user, 'select key, payload from public.premium_contents order by key');
const paper = { title: 'T', statement: 'E', correction: 'C', is_premium: 1 };

async function subscribe(user, end) {
  const plan = await one("insert into public.premium_plans (name, duration_days) values ('M', 30) returning id");
  await db.query(`insert into public.premium_subscriptions
    (user_id, plan_id, user_name, plan_name, duration_days, price, status, expires_at)
    values ($1, $2, 'x', 'M', 30, 0, 'ACTIVE', now() + $3::interval)`, [user, plan.id, end]);
}

test('la partie réservée ne sort que pour un abonné en cours', async () => {
  await as(ADMIN, publish, ['a', 'past_paper', paper, false]);
  await as(ADMIN, publish, ['b', 'mock_exam', paper, false]);
  assert.deepEqual(await open('a'), { title: 'T', statement: 'E', is_premium: 1 });
  assert.deepEqual(await open('b'), { title: 'T', is_premium: 1 });
  await denied(null, 'select * from public.premium_contents');
  await denied(ADMIN, "update public.premium_contents set payload = '{}'");
  await subscribe(ALICE, '1 day');
  await subscribe(BOB, '-1 day');
  assert.deepEqual(await reserved(BOB), []);
  const full = [
    { key: 'a', payload: { correction: 'C' } },
    { key: 'b', payload: { statement: 'E', correction: 'C' } },
  ];
  assert.deepEqual(await reserved(ALICE), full);
  assert.deepEqual(await reserved(ADMIN), full);
});

test('modifier, rendre gratuit ou supprimer suit partout', async () => {
  await as(ADMIN, publish, ['a', 'past_paper', paper, false]);
  await as(ADMIN, publish, ['a', 'past_paper', { ...paper, correction: 'C2' }, false]);
  assert.deepEqual(await reserved(ADMIN), [{ key: 'a', payload: { correction: 'C2' } }]);
  assert.equal((await open('a')).correction, undefined);
  await as(ADMIN, publish, ['a', 'past_paper', { title: 'T', correction: 'C3' }, false]);
  assert.equal((await open('a')).correction, 'C3');
  assert.deepEqual(await reserved(ADMIN), []);
  await as(ADMIN, publish, ['a', 'past_paper', paper, false]);
  await as(ADMIN, publish, ['a', 'past_paper', {}, true]);
  assert.deepEqual(await reserved(ADMIN), []);
});
