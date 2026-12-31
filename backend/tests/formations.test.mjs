import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';
import { ADMIN, ALICE, BOB, as, db, denied, one } from './base.mjs';

const CAROL = '00000000-0000-0000-0000-00000000000c';
const create = "select public.create_training_session('Session', 'PRO', 'OFFICIER', $1) as id";
const status = 'select public.set_training_session_status($1, $2)';
const request = 'select public.request_training_enrollment($1) as id';
const review = 'select public.review_training_enrollment($1, $2, $3)';
const sessions = 'select * from public.training_sessions';
const enrollments = 'select * from public.training_enrollments';

// Alice est formatrice, Bob candidat (PRO, OFFICIER), Carol une autre formatrice.
beforeEach(async () => {
  await db.query("insert into auth.users values ($1, 'c@test', '{}')", [CAROL]);
  await db.query("update public.profiles set role = 'FORMATEUR' where id in ($1, $2)", [ALICE, CAROL]);
});

async function openSession(fee = 0) {
  const [{ id }] = await as(ALICE, create, [fee]);
  await as(ALICE, status, [id, 'OPEN']);
  return one('select * from public.training_sessions where id = $1', [id]);
}

test('la demande arrive au bon formateur, et à lui seul', async () => {
  const session = await openSession();
  assert.match(session.code, /^FORM-[A-Z2-9]{4}-[A-Z2-9]{4}$/);
  const [{ id }] = await as(BOB, request, [` ${session.code.toLowerCase()} `]);
  assert.equal((await as(ALICE, enrollments))[0].candidate_name, 'Candidat');
  assert.equal((await as(CAROL, enrollments)).length, 0);
  assert.equal((await as(CAROL, sessions)).length, 0);
  assert.equal((await as(ADMIN, enrollments)).length, 1);
  await denied(CAROL, review, [id, true, true]);
  await denied(BOB, review, [id, true, true]);
  await as(ALICE, review, [id, true, true]);
  const [mine] = await as(BOB, enrollments);
  assert.deepEqual([mine.status, mine.access], ['APPROVED', 'ACTIVE']);
  assert.equal((await as(BOB, sessions)).length, 1);
});

test('personne n\'écrit directement dans les tables', async () => {
  const session = await openSession();
  await as(BOB, request, [session.code]);
  await denied(BOB, "update public.training_enrollments set status = 'APPROVED'");
  await denied(ALICE, 'update public.training_sessions set fee_amount = 1');
  await denied(BOB, create, [0]);
  await denied(null, sessions);
  await denied(null, request, [session.code]);
  await denied(CAROL, status, [session.id, 'ACTIVE']);
});

test('un brouillon, une session fermée ou un autre concours sont refusés', async () => {
  const [{ id }] = await as(ALICE, create, [0]);
  const { code } = await one('select code from public.training_sessions where id = $1', [id]);
  await denied(BOB, request, [code], /introuvable/);
  await denied(BOB, request, ['FORM-XXXX-XXXX'], /introuvable/);
  await as(ALICE, status, [id, 'OPEN']);
  // Alice prépare Commissaire, concours direct.
  await denied(ALICE, request, [code], /ne correspond pas/);
  await as(ALICE, status, [id, 'ACTIVE']);
  await denied(BOB, request, [code], /n'accepte plus/);
  await denied(ALICE, status, [id, 'OPEN'], /pas possible/);
});

test('une demande annulée ou refusée peut être refaite, pas doublée', async () => {
  const { code } = await openSession();
  const [{ id }] = await as(BOB, request, [code]);
  await denied(BOB, request, [code], /déjà une demande/);
  await denied(CAROL, 'select public.cancel_training_enrollment($1)', [id], /déjà été traitée/);
  await as(BOB, 'select public.cancel_training_enrollment($1)', [id]);
  await denied(ALICE, review, [id, true, true], /déjà été traitée/);
  await as(BOB, request, [code]);
  await as(ALICE, review, [id, false, false]);
  await as(BOB, request, [code]);
  assert.equal((await as(ALICE, enrollments)).length, 1);
  assert.equal((await as(ALICE, enrollments))[0].status, 'PENDING');
});

test('l\'accès suit le paiement, puis passe en lecture seule', async () => {
  const session = await openSession(5000);
  const [{ id }] = await as(BOB, request, [session.code]);
  const access = 'select public.set_training_access($1, $2)';
  const read = async () => (await as(BOB, enrollments))[0].access;
  await as(ALICE, access, [id, true]);
  assert.equal(await read(), 'LOCKED'); // Pas encore validé.
  await as(ALICE, review, [id, true, false]);
  assert.equal(await read(), 'LOCKED');
  await denied(BOB, access, [id, true]);
  await as(ALICE, access, [id, true]);
  assert.equal(await read(), 'ACTIVE');
  await as(ALICE, status, [session.id, 'ACTIVE']);
  await as(ALICE, status, [session.id, 'CLOSED']);
  await as(ALICE, access, [id, false]);
  assert.equal(await read(), 'READ_ONLY');
});

test('un formateur retiré ne voit plus ses inscrits', async () => {
  const { id, code } = await openSession();
  await as(BOB, request, [code]);
  await db.query("update public.profiles set role = 'CANDIDAT' where id = $1", [ALICE]);
  assert.equal((await as(ALICE, enrollments)).length, 0);
  await denied(ALICE, status, [id, 'ACTIVE']);
  await denied(ALICE, create, [0]);
});
