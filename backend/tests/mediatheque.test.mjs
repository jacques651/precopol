import assert from 'node:assert/strict';
import { beforeEach, test } from 'node:test';
import { ADMIN, ALICE, BOB, as, db, denied, one } from './base.mjs';

const CAROL = '00000000-0000-0000-0000-00000000000c';
const MB = 1048576;
const id = (n) => `00000000-0000-0000-0000-0000000000${n}`;
const add = `select public.add_library_file($1, $2, $3, $4, $5,
  target_folder => $6, file_message => $7)`;
const confirm = 'select public.confirm_library_file($1)';
const review = 'select public.review_library_file($1, $2, $3, $4, $5)';
const upload = "insert into storage.objects (bucket_id, name, metadata) values ('mediatheque', $1, $2)";
const newSection = 'insert into public.library_sections (name, trainer_id) values ($1, $2) returning id';
const newFolder = 'insert into public.library_folders (section_id, name) values ($1, $2) returning id';
let section, other, hers;

// ALICE est formatrice, CAROL aussi, BOB est candidat.
beforeEach(async () => {
  await db.query("insert into auth.users values ($1, 'c@test', '{}')", [CAROL]);
  await db.query("update public.profiles set role = 'FORMATEUR', trainer_name = 'Centre ' || name where id in ($1, $2)", [ALICE, CAROL]);
  section = (await one("select id from public.library_sections where name = 'Lois'")).id;
  other = (await one("select id from public.library_sections where name = 'Décrets'")).id;
  hers = (await as(ALICE, newSection, ['Lois', ALICE]))[0].id;
});

async function send(user, n, place, { ext = 'pdf', size = 1000, real = size, folder = null, message = '' } = {}) {
  await as(user, add, [id(n), place, `Texte ${n}`, ext, size, folder, message]);
  await as(user, upload, [`${id(n)}.${ext}`, { size: real }]);
  await as(user, confirm, [id(n)]);
}
const seen = async (user) => [
  (await as(user, 'select id from public.library_files')).length,
  (await as(user, 'select id from storage.objects')).length];
const row = (n) => one('select * from public.library_files where id = $1', [id(n)]);
const accept = (user) => db.query(
  "insert into public.trainer_links (trainer_id, candidate_id, status) values ($1, $2, 'ACCEPTED')", [ALICE, user]);

test('la proposition d\'un candidat reste cachée jusqu\'à l\'accord', async () => {
  await send(BOB, 11, section, { message: ' Utile ' });
  const file = await row(11);
  assert.deepEqual([file.status, file.message], ['PENDING', 'Utile']);
  assert.deepEqual(await seen(ALICE), [0, 0]);
  assert.deepEqual(await seen(BOB), [1, 1]);
  assert.deepEqual(await seen(ADMIN), [1, 1]);
  for (const user of [BOB, ALICE]) await denied(user, review, [id(11), true, null, null, '']);
  await denied(ADMIN, review, [id(11), true, hers, null, ''], /n'existe plus/);
  const folder = (await as(ADMIN, newFolder, [other, 'Police']))[0].id;
  await as(ADMIN, review, [id(11), true, other, folder, '']);
  assert.deepEqual(await seen(ALICE), [1, 1]);
  const accepted = await row(11);
  assert.deepEqual([accepted.section_id, accepted.folder_id], [other, folder]);
  await denied(ADMIN, review, [id(11), false, null, null, ''], /plus en attente/);
});

test('un candidat ne modifie ni ne supprime rien, même ce qu\'il a proposé', async () => {
  await accept(BOB);
  await send(BOB, 11, section);
  await send(ADMIN, 12, section);
  await send(ALICE, 13, hers);
  assert.deepEqual(await seen(BOB), [3, 3]);
  await as(BOB, "update public.library_files set title = 'x'");
  await as(BOB, 'delete from public.library_files');
  await as(BOB, 'delete from storage.objects');
  await as(BOB, "update public.library_sections set name = 'x' || name");
  await as(BOB, 'delete from public.library_sections');
  assert.deepEqual(await seen(BOB), [3, 3]);
  assert.equal((await one("select count(*)::int n from public.library_files where title = 'x'")).n, 0);
  assert.equal((await one("select count(*)::int n from public.library_sections where name not like 'x%'")).n, 13);
  for (const owner of [null, ALICE, BOB]) await denied(BOB, newSection, ['Rubrique', owner]);
  for (const place of [section, hers]) await denied(BOB, newFolder, [place, 'Dossier']);
  await denied(BOB, add, [id(14), hers, 'Texte', 'pdf', 10, null, '']);
  await denied(BOB, "update public.library_files set status = 'ACCEPTED'");
  await denied(BOB, upload, [`${id(11)}.pdf`, {}]);
});

test('un refus reste visible de son auteur seulement', async () => {
  await send(BOB, 11, section);
  await as(ADMIN, review, [id(11), false, null, null, 'Illisible']);
  await as(ADMIN, 'delete from storage.objects');
  assert.deepEqual(await seen(BOB), [1, 0]);
  assert.deepEqual(await seen(ALICE), [0, 0]);
  assert.equal((await row(11)).answer, 'Illisible');
});

test('la médiathèque d\'un formateur est à lui seul, même devant l\'administrateur', async () => {
  const folder = (await as(ALICE, newFolder, [hers, 'Police']))[0].id;
  await send(ALICE, 12, hers, { folder });
  assert.equal((await row(12)).status, 'ACCEPTED');
  for (const user of [ADMIN, CAROL, BOB]) {
    assert.deepEqual(await seen(user), [0, 0]);
    assert.equal((await as(user, 'select * from public.library_sections')).length, 12);
    assert.equal((await as(user, 'select * from public.library_folders')).length, 0);
    assert.equal((await as(user, 'select * from public.library_trainers()')).length, 0);
    await as(user, 'delete from storage.objects');
    await as(user, 'delete from public.library_files');
    await as(user, "update public.library_files set title = 'x'");
    await as(user, "update public.library_sections set name = 'x' where trainer_id is not null");
    await denied(user, newSection, ['Rubrique', ALICE]);
    await denied(user, newFolder, [hers, 'Dossier']);
    await denied(user, add, [id(13), hers, 'Texte', 'pdf', 10, null, '']);
  }
  assert.equal((await as(ADMIN, 'select * from public.library_orphans()')).length, 0);
  assert.deepEqual(await seen(ALICE), [1, 1]);

  await as(ALICE, "update public.library_files set title = 'Nouveau'");
  assert.equal((await row(12)).title, 'Nouveau');
  // Un dossier ne se supprime que vide.
  await denied(ALICE, 'delete from public.library_folders', [], /foreign key/);
  await as(ALICE, 'delete from storage.objects');
  await as(ALICE, 'delete from public.library_files');
  await as(ALICE, 'delete from public.library_folders');
  await as(ALICE, 'delete from public.library_sections');
  assert.equal((await as(ALICE, 'select * from public.library_sections')).length, 12);
});

test('un formateur lit la médiathèque commune sans la modifier', async () => {
  await send(ADMIN, 12, section);
  await send(ALICE, 13, hers);
  assert.deepEqual(await seen(ALICE), [2, 2]);
  await denied(ALICE, add, [id(14), section, 'Texte', 'pdf', 10, null, '']);
  await denied(ALICE, newSection, ['Rubrique', null]);
  await denied(ALICE, newFolder, [section, 'Dossier']);
  await as(ALICE, "update public.library_files set title = 'x' where id = $1", [id(12)]);
  await as(ALICE, 'delete from public.library_files where id = $1', [id(12)]);
  assert.equal((await row(12)).title, 'Texte 12');
  await denied(ALICE, 'update public.library_files set section_id = $1 where id = $2', [section, id(13)]);
});

test('ses candidats : membres acceptés et inscrits validés seulement', async () => {
  await send(ALICE, 12, hers);
  await db.query('savepoint membre');
  await db.query('insert into public.trainer_links (trainer_id, candidate_id) values ($1, $2)', [ALICE, BOB]);
  assert.deepEqual(await seen(BOB), [0, 0]);
  await db.query("update public.trainer_links set status = 'ACCEPTED'");
  assert.deepEqual(await seen(BOB), [1, 1]);
  assert.deepEqual(await as(BOB, 'select * from public.library_trainers()'), [{ id: ALICE, name: 'Centre Alice' }]);
  await db.query("update public.trainer_links set status = 'REFUSED'");
  assert.deepEqual(await seen(BOB), [0, 0]);
  await db.query('rollback to savepoint membre');

  const session = (await as(ALICE, "select public.create_training_session('S', 'PRO', 'OFFICIER', 0) as id"))[0].id;
  await as(ALICE, "select public.set_training_session_status($1, 'OPEN')", [session]);
  const { code } = await one('select code from public.training_sessions');
  const [{ id: request }] = await as(BOB, 'select public.request_training_enrollment($1) as id', [code]);
  assert.deepEqual(await seen(BOB), [0, 0]);
  await as(ALICE, 'select public.review_training_enrollment($1, true, false)', [request]);
  assert.deepEqual(await seen(BOB), [1, 1]);
  // Accès de formateur retiré : ses textes disparaissent, et il ne gère plus rien.
  await as(ADMIN, 'select public.revoke_trainer($1)', [ALICE]);
  assert.deepEqual(await seen(BOB), [0, 0]);
  await as(ALICE, 'delete from public.library_files');
  assert.ok(await row(12));
});

test('un fichier non confirmé est invisible et s\'efface', async () => {
  await as(ADMIN, add, [id(12), section, 'Texte', 'pdf', 1000, null, '']);
  await denied(ADMIN, confirm, [id(12)], /pas arrivé/);
  await denied(CAROL, upload, [`${id(12)}.pdf`, { size: 1 }]);
  await denied(ADMIN, upload, [`${id(12)}.exe`, { size: 1 }]);
  await denied(ADMIN, upload, [`x/${id(12)}.pdf`, { size: 1 }]);
  await as(ADMIN, upload, [`${id(12)}.pdf`, { size: 1000 }]);
  assert.deepEqual(await seen(BOB), [0, 0]);
  await denied(CAROL, confirm, [id(12)], /introuvable/);
  await as(BOB, add, [id(11), section, 'Texte', 'pdf', 1000, null, '']);
  await as(BOB, 'delete from public.library_files');
  assert.equal(await row(11), undefined);
  assert.ok(await row(12));
});

test('les limites de taille et de nombre sont tenues par le serveur', async () => {
  const plan = (n, place, ext, size) => [id(n), place, 'Texte', ext, size, null, ''];
  await denied(ALICE, add, plan(12, hers, 'pdf', 11 * MB), /dépasse 10 Mo/);
  await denied(ALICE, add, plan(12, hers, 'mp4', 26 * MB), /dépasse 25 Mo/);
  await denied(BOB, add, plan(11, section, 'mp4', 11 * MB), /dépasse 10 Mo/);
  await denied(ALICE, add, plan(12, hers, 'exe', 10), /check constraint/);
  // Une taille annoncée fausse est rattrapée à la confirmation.
  await db.exec('savepoint essai');
  await assert.rejects(send(BOB, 11, section, { real: 12 * MB }), /dépasse 10 Mo/);
  await db.exec('rollback to savepoint essai');

  for (let n = 20; n < 26; n++) await send(ALICE, n, hers, { ext: 'mp4', size: 25 * MB });
  await denied(ALICE, add, plan(26, hers, 'pdf', 1), /atteignent 150 Mo/);
  for (let n = 30; n < 35; n++) await send(BOB, n, section);
  await denied(BOB, add, plan(35, section, 'pdf', 1), /5 propositions/);

  await db.query("insert into storage.objects (bucket_id, name, metadata) values ('formations', 'x', $1)", [{ size: 649 * MB }]);
  await send(ADMIN, 41, section, { size: MB / 2 });
  await denied(ADMIN, add, plan(42, section, 'pdf', MB), /est plein/);
});

test('rubriques : un nom par médiathèque, lecture avec un compte', async () => {
  assert.equal((await as(BOB, 'select * from public.library_sections')).length, 12);
  for (const table of ['sections', 'folders', 'files']) {
    await denied(null, `select * from public.library_${table}`);
  }
  await denied(ADMIN, newSection, [' lois ', null], /duplicate key/);
  await denied(ALICE, newSection, ['LOIS', ALICE], /duplicate key/);
  await as(ADMIN, newSection, ['Sport', null]);
  await as(ADMIN, "delete from public.library_sections where name = 'Sport'");
  // Un dossier ne se rattache pas à une autre rubrique que la sienne.
  const folder = (await as(ADMIN, newFolder, [other, 'Police']))[0].id;
  await denied(ADMIN, add, [id(12), section, 'Texte', 'pdf', 10, folder, ''], /foreign key/);
});

test('le compte effacé d\'un formateur emporte sa médiathèque', async () => {
  await as(ALICE, newFolder, [hers, 'Police']);
  await send(ALICE, 12, hers);
  await send(CAROL, 13, (await as(CAROL, newSection, ['Lois', CAROL]))[0].id);
  await as(ALICE, 'select public.delete_my_account()');
  assert.equal(await row(12), undefined);
  // Il reste le fichier, que seul l'administrateur voit et efface.
  const left = 'select * from public.library_orphans() as name';
  assert.deepEqual(await as(CAROL, left), []);
  assert.deepEqual(await as(ADMIN, left), [{ name: `${id(12)}.pdf` }]);
  await as(ADMIN, 'delete from storage.objects');
  assert.deepEqual(await seen(CAROL), [1, 1]);
  assert.deepEqual(await as(ADMIN, left), []);
});
