import assert from 'node:assert/strict';
import { test } from 'node:test';
import { ADMIN, ALICE, BOB, as, db, denied, one } from './base.mjs';

const apply = `insert into public.trainer_applications
  (display_name, city, bio, phone, show_phone, listed, experience)
  values ('Centre A', 'Bobo', 'Cours du soir', '70000000', $1, $2, 'Dix ans')`;
const ask = 'select public.request_trainer_link($1, $2) as id';
const review = 'select public.review_trainer_link($1, $2)';
const end = 'select public.end_trainer_link($1)';

async function approve(showPhone = false, listed = true) {
  await as(ALICE, apply, [showPhone, listed]);
  const { id } = await one("select id from public.trainer_applications where status = 'PENDING'");
  await as(ADMIN, 'select public.review_trainer_application($1, true)', [id]);
}
const list = (user) => as(user, 'select * from public.public_trainers()');

test('un formateur apparaît dans la liste publique après validation seulement', async () => {
  await as(ALICE, apply, [false, true]);
  assert.equal((await list(null)).length, 0);
  assert.equal((await as(BOB, 'select * from public.trainer_applications')).length, 0);
  const { id } = await one('select id from public.trainer_applications');
  await as(ADMIN, 'select public.review_trainer_application($1, true)', [id]);
  const rows = await list(null);
  assert.deepEqual(rows, [{ id: ALICE, name: 'Centre A', city: 'Bobo', specialties: '', bio: 'Cours du soir', phone: '' }]);
});

test('le formateur choisit ce qu\'il montre', async () => {
  await approve(true);
  assert.equal((await list(BOB))[0].phone, '70000000');
  const save = 'select public.save_my_trainer_card($1)';
  await denied(BOB, save, [{ listed: true }]);
  await denied(null, save, [{ listed: true }]);
  await as(ALICE, save, [{ city: ' Ouaga ', phone: '70000000', listed: true }]);
  assert.deepEqual([(await list(null))[0].city, (await list(null))[0].phone], ['Ouaga', '']);
  assert.equal((await as(ALICE, 'select * from public.my_trainer_card()'))[0].phone, '70000000');
  assert.equal((await as(BOB, 'select * from public.my_trainer_card()')).length, 0);
  await as(ALICE, save, [{ city: 'Ouaga', listed: false }]);
  assert.equal((await list(null)).length, 0);
  await denied(BOB, ask, [ALICE, ''], /plus dans la liste/);
});

test('les tables ne se lisent ni ne se modifient directement', async () => {
  await approve();
  for (const table of ['trainer_cards', 'trainer_links']) {
    for (const user of [null, ALICE, BOB]) {
      await denied(user, `select * from public.${table}`);
      await denied(user, `delete from public.${table}`);
    }
  }
  await denied(BOB, `insert into public.trainer_links (trainer_id, candidate_id, status)
    values ('${ALICE}', '${BOB}', 'ACCEPTED')`);
});

test('une demande acceptée par le formateur fait un membre', async () => {
  await approve();
  await denied(null, ask, [ALICE, '']);
  await denied(ALICE, ask, [ALICE, ''], /vous-même/);
  await denied(BOB, ask, [ADMIN, ''], /plus dans la liste/);
  const [{ id }] = await as(BOB, ask, [ALICE, ' Bonjour ']);
  await denied(BOB, ask, [ALICE, ''], /déjà en attente/);

  const [asked] = await as(ALICE, 'select * from public.my_members()');
  assert.deepEqual([asked.name, asked.message, asked.status], ['Candidat', 'Bonjour', 'PENDING']);
  // Ni le candidat ni l'administrateur ne répond à la place du formateur.
  await denied(BOB, review, [id, true]);
  await denied(ADMIN, review, [id, true], /plus en attente/);
  assert.equal((await as(ADMIN, 'select * from public.my_members()')).length, 0);
  assert.equal((await as(BOB, 'select * from public.my_members()')).length, 0);

  await as(ALICE, review, [id, true]);
  assert.equal((await as(ALICE, 'select * from public.my_members()'))[0].status, 'ACCEPTED');
  const [mine] = await as(BOB, 'select * from public.my_trainers()');
  assert.deepEqual([mine.name, mine.status], ['Centre A', 'ACCEPTED']);
  await denied(BOB, ask, [ALICE, ''], /déjà membre/);
  await denied(ADMIN, end, [id], /n'existe plus/);
  await as(BOB, end, [id]);
  assert.equal((await as(ALICE, 'select * from public.my_members()')).length, 0);
});

test('après un refus ou un retrait, il faut attendre une semaine', async () => {
  await approve();
  const [{ id }] = await as(BOB, ask, [ALICE, '']);
  await as(ALICE, review, [id, false]);
  await denied(BOB, ask, [ALICE, ''], /une semaine/);
  await denied(BOB, end, [id], /n'existe plus/);
  await db.query("update public.trainer_links set reviewed_at = now() - interval '8 days'");
  assert.equal((await as(BOB, ask, [ALICE, '']))[0].id, id);
  await as(ALICE, review, [id, true]);
  await as(ALICE, end, [id]);
  assert.equal((await as(BOB, 'select * from public.my_trainers()'))[0].status, 'REFUSED');
  await denied(BOB, ask, [ALICE, ''], /une semaine/);
});

test("retirer l'accès d'un formateur efface sa fiche et ses membres", async () => {
  await approve();
  await as(BOB, ask, [ALICE, '']);
  await as(ADMIN, 'select public.revoke_trainer($1)', [ALICE]);
  assert.equal((await list(null)).length, 0);
  assert.equal((await as(BOB, 'select * from public.my_trainers()')).length, 0);
  assert.equal((await one('select count(*)::int as n from public.trainer_cards')).n, 0);
});

test('dix demandes en attente au plus', async () => {
  await approve();
  for (let i = 0; i < 10; i++) {
    const id = `00000000-0000-0000-0000-0000000001${String(i).padStart(2, '0')}`;
    await db.query('insert into auth.users values ($1, $2, $3)', [id, `${id}@test`, {}]);
    await db.query('insert into public.trainer_links (trainer_id, candidate_id) values ($1, $2)', [id, BOB]);
  }
  await denied(BOB, ask, [ALICE, ''], /10 demandes/);
});
