// Vérifie les règles d'accès sur un vrai PostgreSQL embarqué (PGlite), avec
// une imitation minimale des schémas et rôles fournis par Supabase.
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { before, beforeEach, afterEach, test } from 'node:test';
import { PGlite } from '@electric-sql/pglite';

const ALICE = '00000000-0000-0000-0000-00000000000a';
const BOB = '00000000-0000-0000-0000-00000000000b';
const ADMIN = '00000000-0000-0000-0000-0000000000ad';

const db = new PGlite();

async function as(user, sql, params) {
  await db.query("select set_config('request.jwt.claim.sub', $1, true)", [user ?? '']);
  await db.exec(`set local role ${user ? 'authenticated' : 'anon'}`);
  try {
    return (await db.query(sql, params)).rows;
  } finally {
    // Après une erreur, la transaction est annulée par `denied`.
    await db.exec('reset role').catch(() => {});
  }
}

async function denied(user, sql, params, pattern = /permission denied|row-level security|Réservé/) {
  await db.exec('savepoint essai');
  await assert.rejects(as(user, sql, params), pattern);
  await db.exec('rollback to savepoint essai');
}

const one = async (sql, params) => (await db.query(sql, params)).rows[0];

before(async () => {
  await db.exec(`
    create role anon nologin;
    create role authenticated nologin;
    create schema auth;
    grant usage on schema auth, public to anon, authenticated;
    create table auth.users (
      id uuid primary key, email text, raw_user_meta_data jsonb);
    create function auth.uid() returns uuid language sql stable as $$
      select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
    -- Supabase ouvre par défaut les nouvelles tables et fonctions : les
    -- migrations doivent donc retirer ces droits elles-mêmes.
    alter default privileges in schema public grant all on tables to anon, authenticated;
    alter default privileges in schema public grant execute on functions to anon, authenticated;
  `);
  const folder = new URL('../supabase/migrations/', import.meta.url);
  for (const file of readdirSync(folder).sort()) {
    await db.exec(readFileSync(new URL(file, folder), 'utf8'));
  }
});

beforeEach(async () => {
  await db.exec('begin');
  for (const [id, meta] of [
    [ALICE, { name: ' Alice ', cycle: 'COMMISSAIRE', concours_type: 'DIRECT', role: 'ADMIN' }],
    [BOB, { cycle: 'INCONNU' }],
    [ADMIN, { name: 'Admin' }],
  ]) {
    await db.query('insert into auth.users values ($1, $2, $3)', [id, `${id}@test`, meta]);
  }
  await db.query("update public.profiles set role = 'ADMIN' where id = $1", [ADMIN]);
});
afterEach(() => db.exec('rollback'));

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
