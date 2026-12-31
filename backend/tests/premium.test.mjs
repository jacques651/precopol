import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';
import { ADMIN, ALICE, BOB, as, db, denied, one } from './base.mjs';

const request = 'select public.request_premium($1) as id';
const review = 'select public.review_premium_request($1, $2)';
const mine = 'select * from public.premium_subscriptions order by requested_at, expires_at';
const addPlan = "insert into public.premium_plans (name, duration_days, price) values ('Mensuel', 30, 2000)";
const ask = async (user, id) => (await as(user, request, [id]))[0].id;
let plan;

beforeEach(async () => {
  await as(ADMIN, addPlan);
  plan = (await one('select id from public.premium_plans')).id;
});

test('seul l\'administrateur crée et valide', async () => {
  await denied(BOB, addPlan);
  await as(BOB, 'update public.premium_plans set active = false');
  assert.equal((await as(null, 'select * from public.premium_plans where active')).length, 1);
  const id = await ask(BOB, plan);
  await denied(BOB, review, [id, true]);
  await denied(BOB, "update public.premium_subscriptions set status = 'ACTIVE'");
  await denied(null, request, [plan]);
  assert.equal((await as(ALICE, mine)).length, 0);
  await as(ADMIN, review, [id, true]);
  const [row] = await as(BOB, mine);
  assert.equal(row.status, 'ACTIVE');
  assert.equal(Math.round((row.expires_at - row.starts_at) / 864e5), 30);
  await denied(ADMIN, review, [id, false], /déjà été traitée/);
});

test('une seule demande à la fois, et seulement pour une offre proposée', async () => {
  const id = await ask(BOB, plan);
  await denied(BOB, request, [plan], /déjà une demande/);
  await as(ADMIN, review, [id, false]);
  assert.equal((await as(BOB, mine))[0].expires_at, null);
  await as(ADMIN, 'update public.premium_plans set active = false where id = $1', [plan]);
  await denied(BOB, request, [plan], /plus proposée/);
});

test('un renouvellement prolonge la période en cours', async () => {
  await as(ADMIN, review, [await ask(BOB, plan), true]);
  await as(ADMIN, review, [await ask(BOB, plan), true]);
  const rows = await as(BOB, mine);
  const ends = rows.map((r) => r.expires_at).sort((a, b) => a - b);
  assert.equal(Math.round((ends[1] - ends[0]) / 864e5), 30);
  // Une période déjà finie ne compte pas.
  await db.query("update public.premium_subscriptions set expires_at = now() - interval '90 days'");
  await as(ADMIN, review, [await ask(BOB, plan), true]);
  const last = await one('select max(expires_at) - now() as left from public.premium_subscriptions');
  assert.equal(last.left.days ?? Math.round(parseInt(last.left, 10)), 30);
});
