-- PRECO-POL · contenus du formateur : cours, fiches, questions, épreuves et
-- annales, rangés comme sa médiathèque.
--
-- Mêmes rubriques et mêmes dossiers que la médiathèque, tenus séparés par
-- `library_sections.space`. Un contenu écrit dans l'application est une ligne de
-- `library_items` ; un document importé reste une ligne de `library_files`.
-- Le formateur gère les siens, ses candidats acceptés les lisent, personne
-- d'autre ne les voit, pas même l'administrateur.

-- ------------------------------------------------------------- Espaces

alter table public.library_sections
  add column space text not null default 'FILES' check (space in
    ('FILES', 'COURSES', 'CARDS', 'QUESTIONS', 'EXAMS', 'PAPERS')),
  -- Les contenus communs restent dans `shared_contents`.
  add constraint library_sections_space_owner
    check (space = 'FILES' or trainer_id is not null),
  add constraint library_sections_id_space_key unique (id, space);

drop index public.library_sections_name_idx;
create unique index library_sections_name_idx on public.library_sections
  (trainer_id, space, lower(btrim(name))) nulls not distinct;

-- Un dossier déplacé emporte ses fichiers dans la nouvelle rubrique.
alter table public.library_files
  drop constraint library_files_folder_id_section_id_fkey,
  add constraint library_files_folder_id_section_id_fkey
    foreign key (folder_id, section_id)
    references public.library_folders (id, section_id) on update cascade;

-- ------------------------------------------------------------ Contenus

create table public.library_items (
  id         uuid primary key default gen_random_uuid(),
  section_id uuid not null,
  folder_id  uuid,
  -- Celui de sa rubrique : un cours ne se range pas parmi les questions.
  space      text not null check (space <> 'FILES'),
  title      text not null check (char_length(btrim(title)) between 1 and 500),
  body       jsonb not null default '{}' check (jsonb_typeof(body) = 'object'),
  -- Écrits par le serveur.
  size_bytes int not null default 0 check (size_bytes <= 200000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (section_id, space) references public.library_sections (id, space),
  foreign key (folder_id, section_id)
    references public.library_folders (id, section_id) on update cascade
);
create index library_items_section_idx on public.library_items (section_id, folder_id);

-- Taille réelle, et limites par formateur : 3 000 contenus et 15 Mo.
create function private.check_library_item() returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
  trainer uuid := (select trainer_id from public.library_sections where id = new.section_id);
  used record;
begin
  new.updated_at := now();
  new.size_bytes := octet_length(new.body::text);
  if new.size_bytes > 200000 then
    raise exception 'Ce texte est trop long. Partagez-le en plusieurs contenus.'
      using errcode = 'P0001';
  end if;
  -- Un ajout à la fois : les limites ne se contournent pas par envois groupés.
  perform 1 from public.profiles where id = trainer for update;
  select count(*) as items, coalesce(sum(i.size_bytes), 0) as bytes into used
  from public.library_items i join public.library_sections s on s.id = i.section_id
  where s.trainer_id = trainer and i.id <> new.id;
  if used.items >= 3000 or used.bytes + new.size_bytes > 15 * 1048576 then
    raise exception 'Vos contenus atteignent la limite. Supprimez-en avant d''en ajouter.'
      using errcode = 'P0001';
  end if;
  return new;
end;
$$;
create trigger library_items_check before insert or update of title, body
  on public.library_items
  for each row execute function private.check_library_item();

-- Espace fermé faute d'abonnement : lire et supprimer restent possibles.
create trigger library_items_access before insert or update on public.library_items
  for each row execute function private.require_trainer_access();

-- Le compte effacé d'un formateur emporte aussi ses contenus.
create or replace function private.forget_library() returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  delete from public.library_items where section_id in
    (select id from public.library_sections where trainer_id = old.id);
  delete from public.library_files where section_id in
    (select id from public.library_sections where trainer_id = old.id);
  delete from public.library_folders where section_id in
    (select id from public.library_sections where trainer_id = old.id);
  delete from public.library_sections where trainer_id = old.id;
  return old;
end;
$$;

-- -------------------------------------------------------------- Droits

alter table public.library_items enable row level security;
revoke all on public.library_items from public, anon, authenticated;
grant select, delete on public.library_items to authenticated;
grant insert (section_id, folder_id, space, title, body),
  update (section_id, folder_id, title, body) on public.library_items to authenticated;
grant insert (space) on public.library_sections to authenticated;
grant update (section_id) on public.library_folders to authenticated;

-- Lire une rubrique donne le droit de lire ses contenus.
create policy library_items_select on public.library_items
  for select to authenticated
  using (section_id in (select id from public.library_sections));
create policy library_items_insert on public.library_items
  for insert to authenticated with check (private.manages_section(section_id));
-- Vaut aussi pour la rubrique d'arrivée d'un contenu déplacé.
create policy library_items_update on public.library_items
  for update to authenticated using (private.manages_section(section_id));
create policy library_items_delete on public.library_items
  for delete to authenticated using (private.manages_section(section_id));

revoke all on function private.check_library_item()
  from public, anon, authenticated;
