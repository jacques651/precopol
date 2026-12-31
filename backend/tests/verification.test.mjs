import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { db } from './base.mjs';

const sql = readFileSync(new URL('../supabase/verification/verifier.sql', import.meta.url), 'utf8');

test('le script de vérification passe', async () => {
  await assert.rejects(db.exec(sql), /^error: VERIFICATION REUSSIE/);
});

test('le script de vérification voit une table ouverte', async () => {
  await db.exec('alter table public.forum_posts disable row level security');
  await assert.rejects(db.exec(sql), /Tables sans protection : forum_posts/);
});
