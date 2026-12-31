import assert from 'node:assert/strict';
import { test } from 'node:test';
import { ADMIN, ALICE, BOB, as, db, denied, one } from './base.mjs';

test("l'inscription crée un profil candidat, même si un autre rôle est demandé", async () => {
  const alice = await one('select * from public.profiles where id = $1', [ALICE]);
  assert.equal(alice.name, 'Alice');
  assert.equal(alice.cycle, 'COMMISSAIRE');
  assert.equal(alice.concours_type, 'DIRECT');
  assert.equal(alice.role, 'CANDIDAT');
  const bob = await one('select * from public.profiles where id = $1', [BOB]);
  assert.deepEqual([bob.name, bob.cycle], ['Candidat', 'OFFICIER']);
});

test('chacun ne voit que son profil, et l\'administrateur les voit tous', async () => {
  assert.equal((await as(ALICE, 'select * from public.profiles')).length, 1);
  assert.equal((await as(ADMIN, 'select * from public.profiles')).length, 3);
  await denied(null, 'select * from public.profiles');
});

test('un candidat ne peut pas changer son rôle', async () => {
  await denied(ALICE, "update public.profiles set role = 'ADMIN'");
  await denied(ALICE, "update public.profiles set trainer_name = 'X'");
  await denied(ALICE, `insert into public.profiles (id, role) values ('${ALICE}', 'ADMIN')`);
  await denied(ALICE, 'delete from public.profiles');
  const { role } = await one('select role from public.profiles where id = $1', [ALICE]);
  assert.equal(role, 'CANDIDAT');
});

test('un candidat modifie son profil, pas celui des autres', async () => {
  await as(ALICE, "update public.profiles set name = 'Alice K'");
  const rows = (await db.query('select id, name from public.profiles')).rows;
  assert.deepEqual(rows.filter((r) => r.name === 'Alice K').map((r) => r.id), [ALICE]);
});

test('une demande est toujours au nom de son auteur et en attente', async () => {
  await denied(ALICE, `insert into public.trainer_applications (user_id, display_name) values ('${BOB}', 'X')`);
  await denied(ALICE, "insert into public.trainer_applications (display_name, status) values ('X', 'APPROVED')");
  await as(ALICE, "insert into public.trainer_applications (display_name) values ('Centre A')");
  await denied(ALICE, "insert into public.trainer_applications (display_name) values ('Encore')", [], /one_pending/);
  assert.equal((await as(BOB, 'select * from public.trainer_applications')).length, 0);
  assert.equal((await as(ADMIN, 'select * from public.trainer_applications')).length, 1);
  await denied(ALICE, "update public.trainer_applications set status = 'APPROVED'");
});

test("seul l'administrateur valide une demande, puis peut retirer l'accès", async () => {
  await as(ALICE, "insert into public.trainer_applications (display_name) values ('Centre A')");
  const { id } = await one('select id from public.trainer_applications');
  const review = 'select public.review_trainer_application($1, $2)';
  await denied(ALICE, review, [id, true]);
  await denied(null, review, [id, true]);
  await as(ADMIN, review, [id, true]);
  let alice = await one('select * from public.profiles where id = $1', [ALICE]);
  assert.deepEqual([alice.role, alice.trainer_name], ['FORMATEUR', 'Centre A']);
  await denied(ADMIN, review, [id, false], /déjà été traitée/);
  // Un formateur n'est pas administrateur.
  assert.equal((await as(ALICE, 'select * from public.profiles')).length, 1);
  await denied(ALICE, 'select public.revoke_trainer($1)', [ALICE]);

  await as(ADMIN, 'select public.revoke_trainer($1)', [ALICE]);
  alice = await one('select * from public.profiles where id = $1', [ALICE]);
  assert.deepEqual([alice.role, alice.trainer_name], ['CANDIDAT', null]);
  await as(ALICE, "insert into public.trainer_applications (display_name) values ('Retour')");
});

test('refuser une demande ne donne aucun droit', async () => {
  await as(BOB, "insert into public.trainer_applications (display_name) values ('Centre B')");
  const { id } = await one('select id from public.trainer_applications');
  await as(ADMIN, 'select public.review_trainer_application($1, false, $2)', [id, ' Dossier incomplet ']);
  const row = await one('select * from public.trainer_applications');
  assert.deepEqual([row.status, row.note, row.reviewed_by], ['REFUSED', 'Dossier incomplet', ADMIN]);
  assert.equal((await one('select role from public.profiles where id = $1', [BOB])).role, 'CANDIDAT');
});

test('supprimer son compte n\'efface que le sien', async () => {
  await denied(null, 'select public.delete_my_account()');
  await denied(ADMIN, 'select public.delete_my_account()', [], /administrateur/);
  await as(ALICE, 'select public.delete_my_account()');
  const ids = (await db.query('select id from auth.users order by id')).rows.map((r) => r.id);
  assert.deepEqual(ids, [BOB, ADMIN]);
  assert.equal(await one('select 1 from public.profiles where id = $1', [ALICE]), undefined);
});

test('seul un formateur change le nom de son centre', async () => {
  const rename = 'select public.set_my_center_name($1)';
  await denied(BOB, rename, ['Centre B']);
  await db.query("update public.profiles set role = 'FORMATEUR' where id = $1", [ALICE]);
  await as(ALICE, rename, [' Centre A ']);
  await denied(ALICE, rename, ['  '], /120 caractères/);
  assert.equal((await one('select trainer_name from public.profiles where id = $1', [ALICE])).trainer_name, 'Centre A');
  assert.equal((await one('select trainer_name from public.profiles where id = $1', [BOB])).trainer_name, null);
});
