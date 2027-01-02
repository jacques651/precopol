// Vérifie les règles d'accès sur un vrai PostgreSQL embarqué (PGlite), avec
// une imitation minimale des schémas et rôles fournis par Supabase.
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { before, beforeEach, afterEach } from 'node:test';
import { PGlite } from '@electric-sql/pglite';

export const ALICE = '00000000-0000-0000-0000-00000000000a';
export const BOB = '00000000-0000-0000-0000-00000000000b';
export const ADMIN = '00000000-0000-0000-0000-0000000000ad';

export const db = new PGlite();

export async function as(user, sql, params) {
  await db.query("select set_config('request.jwt.claim.sub', $1, true)", [user ?? '']);
  await db.exec(`set local role ${user ? 'authenticated' : 'anon'}`);
  try {
    return (await db.query(sql, params)).rows;
  } finally {
    // Après une erreur, la transaction est annulée par `denied`.
    await db.exec('reset role').catch(() => {});
  }
}

export async function denied(user, sql, params, pattern = /permission denied|row-level security|Réservé/) {
  await db.exec('savepoint essai');
  await assert.rejects(as(user, sql, params), pattern);
  await db.exec('rollback to savepoint essai');
}

export const one = async (sql, params) => (await db.query(sql, params)).rows[0];

before(async () => {
  await db.exec(`
    create role anon nologin;
    create role authenticated nologin;
    create role service_role nologin bypassrls;
    create schema auth;
    grant usage on schema auth, public to anon, authenticated, service_role;
    create table auth.users (
      id uuid primary key, email text, raw_user_meta_data jsonb);
    create function auth.uid() returns uuid language sql stable as $$
      select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
    -- Espace de fichiers, réduit à ce que les migrations utilisent.
    create schema storage;
    grant usage on schema storage to anon, authenticated;
    create table storage.buckets (id text primary key, name text, public boolean,
      file_size_limit bigint, allowed_mime_types text[]);
    create table storage.objects (id uuid primary key default gen_random_uuid(),
      bucket_id text references storage.buckets (id), name text, metadata jsonb);
    alter table storage.objects enable row level security;
    grant all on storage.objects to anon, authenticated;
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
