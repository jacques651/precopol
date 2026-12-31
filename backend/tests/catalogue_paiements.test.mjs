import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';
import { ADMIN, ALICE, BOB, as, db, denied, one } from './base.mjs';

const CAROL = '00000000-0000-0000-0000-00000000000c';
const PAYMENT = '00000000-0000-0000-0000-0000000000f1';
const list = 'select public.set_training_session_details($1, $2)';
const status = 'select public.set_training_session_status($1, $2)';
const catalogue = 'select * from public.open_training_sessions()';
const ask = 'select public.request_listed_training($1) as id';
const save = 'select public.save_training_payment($1)';
const remove = 'select public.delete_training_payment($1)';
const payments = 'select * from public.training_payments';
let session;

// Alice est formatrice, Bob candidat (PRO, OFFICIER), Carol une autre formatrice.
beforeEach(async () => {
  await db.query("insert into auth.users values ($1, 'c@test', '{}')", [CAROL]);
  await db.query("update public.profiles set role = 'FORMATEUR' where id in ($1, $2)", [ALICE, CAROL]);
  session = (await as(ALICE,
    "select public.create_training_session('Session', 'PRO', 'OFFICIER', 5000) as id"))[0].id;
  await as(ALICE, status, [session, 'OPEN']);
});

test("une session n'est annoncée que si son formateur le demande", async () => {
  assert.equal((await as(BOB, catalogue)).length, 0);
  await denied(BOB, ask, [session], /plus proposée/);
  await denied(CAROL, list, [session, { listed: true, center: 'Alice' }]);
  await denied(BOB, list, [session, { listed: true, center: 'Alice' }]);
  await denied(null, catalogue);
  await as(ALICE, list, [session, { listed: true, center: 'Alice' }]);
  const [row] = await as(BOB, catalogue);
  assert.deepEqual([row.name, row.center, Number(row.fee_amount)], ['Session', 'Alice', 5000]);
  assert.equal('code' in row, false);
  // Le catalogue n'ouvre pas la lecture de la table, donc pas le code.
  assert.equal((await as(BOB, 'select * from public.training_sessions')).length, 0);
});

test('le catalogue suit le concours, la demande et l\'état de la session', async () => {
  await as(ALICE, list, [session, { listed: true, center: 'Alice' }]);
  await db.query("update public.profiles set cycle = 'COMMISSAIRE' where id = $1", [BOB]);
  assert.equal((await as(BOB, catalogue)).length, 0);
  await denied(BOB, ask, [session], /ne correspond pas/);
  await db.query("update public.profiles set cycle = 'OFFICIER' where id = $1", [BOB]);
  await as(BOB, ask, [session]);
  assert.equal((await as(BOB, catalogue)).length, 0);
  await denied(BOB, ask, [session], /déjà une demande/);
  await db.query('delete from public.training_enrollments');
  await as(ALICE, status, [session, 'ACTIVE']);
  assert.equal((await as(BOB, catalogue)).length, 0);
  await denied(BOB, ask, [session], /n'accepte plus/);
});

test('le candidat lit ses paiements, le formateur seul les écrit', async () => {
  await as(ALICE, list, [session, { listed: true, center: 'Alice' }]);
  const enrollment_id = (await as(BOB, ask, [session]))[0].id;
  const payment = { id: PAYMENT, enrollment_id, amount: 2000, expected_amount: 5000, status: 'PARTIEL' };
  await denied(BOB, save, [payment]);
  await denied(CAROL, save, [payment]);
  await as(ALICE, save, [payment]);
  await as(ALICE, save, [{ ...payment, amount: 5000, status: 'PAYE' }]);
  const [mine, ...others] = await as(BOB, payments);
  assert.deepEqual([Number(mine.amount), mine.status, others.length], [5000, 'PAYE', 0]);
  assert.equal((await as(CAROL, payments)).length, 0);
  assert.equal((await as(ADMIN, payments)).length, 1);
  await denied(BOB, 'update public.training_payments set amount = 0');
  await denied(BOB, remove, [PAYMENT]);
  await as(ALICE, remove, [PAYMENT]);
  await as(ALICE, remove, [PAYMENT]);
  assert.equal((await as(BOB, payments)).length, 0);
});

test("un formateur ne peut pas s'approprier le paiement d'un autre", async () => {
  await as(ALICE, list, [session, { listed: true, center: 'Alice' }]);
  const enrollment_id = (await as(BOB, ask, [session]))[0].id;
  await as(ALICE, save, [{ id: PAYMENT, enrollment_id, amount: 1, status: 'PAYE' }]);
  const [{ id: other }] = await as(CAROL,
    "select public.create_training_session('Autre', 'PRO', 'OFFICIER', 0) as id");
  await as(CAROL, status, [other, 'OPEN']);
  await as(CAROL, list, [other, { listed: true, center: 'Alice' }]);
  const theirs = (await as(BOB, ask, [other]))[0].id;
  await denied(CAROL, save, [{ id: PAYMENT, enrollment_id: theirs, amount: 9, status: 'DU' }],
    /autre inscription/);
  assert.equal(Number((await one(payments)).amount), 1);
  await denied(ALICE, save, [{ id: PAYMENT, enrollment_id, amount: -1, status: 'PAYE' }], /check constraint/);
});

test('le formateur tient à jour le centre, les dates et la séance', async () => {
  const details = { center: ' Centre A ', starts_on: '2027-01-04', ends_on: '2027-03-01',
    next_meeting_at: '2027-01-09T09:00:00Z' };
  await as(ALICE, list, [session, details]);
  const row = await one('select * from public.training_sessions');
  assert.deepEqual([row.center, row.listed, row.next_meeting_at.toISOString()],
    ['Centre A', false, '2027-01-09T09:00:00.000Z']);
  await denied(ALICE, list, [session, { ...details, ends_on: '2027-01-01' }], /avant la date de début/);
  await as(ALICE, list, [session, {}]);
  assert.equal((await one('select * from public.training_sessions')).starts_on, null);
});
