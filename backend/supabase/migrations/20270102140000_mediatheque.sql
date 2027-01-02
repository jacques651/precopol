-- PRECO-POL · médiathèques : rubriques, dossiers, fichiers et propositions.
--
-- Il y en a deux sortes, tenues séparées par `library_sections.trainer_id` :
-- - la médiathèque commune (null), lue par tous les comptes et gérée par
--   l'administrateur. Un candidat y propose un fichier, caché jusqu'à l'accord
--   de l'administrateur ; il ne modifie ni ne supprime rien ;
-- - celle de chaque formateur, gérée par lui seul et lue par ses candidats.
--   L'administrateur ne la voit pas.
--
-- Les fichiers sont dans un espace privé de Supabase Storage :
-- <fichier>.<extension>. Chaque fichier est d'abord déclaré
-- (`add_library_file`), puis envoyé, puis confirmé (`confirm_library_file`) :
-- personne ne peut remplir l'espace sans passer par les limites.

-- ---------------------------------------------------------------- Tables

create table public.library_sections (
  id         uuid primary key default gen_random_uuid(),
  -- Formateur à qui est la médiathèque, ou null pour la commune.
  trainer_id uuid references public.profiles (id) on delete cascade,
  name       text not null check (char_length(btrim(name)) between 1 and 80),
  position   int not null default 0,
  created_at timestamptz not null default now()
);
create unique index library_sections_name_idx on public.library_sections
  (trainer_id, lower(btrim(name))) nulls not distinct;

create table public.library_folders (
  id         uuid primary key default gen_random_uuid(),
  -- Une rubrique ou un dossier ne se supprime que vide.
  section_id uuid not null references public.library_sections (id),
  name       text not null check (char_length(btrim(name)) between 1 and 80),
  created_at timestamptz not null default now(),
  unique (id, section_id)
);
create unique index library_folders_name_idx
  on public.library_folders (section_id, lower(btrim(name)));

create table public.library_files (
  id          uuid primary key,
  section_id  uuid not null references public.library_sections (id),
  folder_id   uuid,
  title       text not null check (char_length(btrim(title)) between 1 and 160),
  extension   text not null check (extension in (
                'pdf', 'doc', 'docx', 'xls', 'xlsx', 'jpg', 'jpeg', 'png',
                'mp3', 'm4a', 'ogg', 'opus', 'wav', 'mp4', 'webm', 'mov')),
  size_bytes  bigint not null check (size_bytes > 0),
  -- Personne qui l'a ajouté ou proposé.
  owner_id    uuid references public.profiles (id) on delete set null,
  status      text not null default 'PENDING'
              check (status in ('PENDING', 'ACCEPTED', 'REFUSED')),
  -- Faux tant que l'envoi n'est pas terminé.
  ready       boolean not null default false,
  -- Mot du candidat, puis réponse de l'administrateur.
  message     text not null default '' check (char_length(message) <= 300),
  answer      text not null default '' check (char_length(answer) <= 300),
  created_at  timestamptz not null default now(),
  reviewed_at timestamptz,
  foreign key (folder_id, section_id)
    references public.library_folders (id, section_id)
);
create index library_files_section_idx on public.library_files (section_id, folder_id);
create index library_files_owner_idx on public.library_files (owner_id);
create index library_files_pending_idx on public.library_files (created_at)
  where status = 'PENDING';

-- ----------------------------------------------------- Fonctions internes

-- Candidat accepté par ce formateur, ou inscrit validé à l'une de ses sessions.
create function private.follows_trainer(target uuid) returns boolean
language sql stable security definer set search_path = ''
as $$
  select private.is_staff(target) and (exists (
    select 1 from public.trainer_links
    where trainer_id = target and candidate_id = (select auth.uid())
      and status = 'ACCEPTED'
  ) or exists (
    select 1 from public.training_enrollments e
    join public.training_sessions s on s.id = e.session_id
    where s.trainer_id = target and e.candidate_id = (select auth.uid())
      and e.status = 'APPROVED'
  ));
$$;

-- `target` : formateur à qui est la médiathèque, ou null pour la commune.
create function private.manages_library(target uuid) returns boolean
language sql stable security definer set search_path = ''
as $$
  select case when target is null then private.is_admin()
              else target = (select auth.uid()) and private.is_trainer() end;
$$;

create function private.manages_section(target uuid) returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.library_sections
    where id = target and private.manages_library(trainer_id));
$$;

-- Taille maximale d'un fichier, en octets. L'offre gratuite de Supabase donne
-- 1 Go de stockage et 5 Go de téléchargements par mois pour toute la plateforme.
create function private.library_max_bytes(file_extension text, manager boolean)
returns bigint
language sql immutable set search_path = ''
as $$
  select 1048576::bigint * case
    when manager and file_extension in ('mp4', 'webm', 'mov') then 25
    when manager and file_extension in ('mp3', 'm4a', 'ogg', 'opus', 'wav') then 15
    else 10 end;
$$;

-- Refuse un fichier trop lourd, ou qui ferait dépasser une limite commune.
-- `already` : ce que ce fichier occupe déjà.
create function private.check_library_space(
  file_id uuid, target_section uuid, file_extension text, bytes bigint, already bigint
) returns void
language plpgsql security definer set search_path = ''
as $$
declare
  trainer uuid := (select trainer_id from public.library_sections where id = target_section);
  max_bytes bigint := private.library_max_bytes(
    file_extension, private.manages_section(target_section));
begin
  if bytes > max_bytes then
    raise exception 'Ce fichier dépasse % Mo.', max_bytes / 1048576 using errcode = 'P0001';
  end if;
  if trainer is not null and bytes + coalesce((
    select sum(f.size_bytes) from public.library_files f
    join public.library_sections s on s.id = f.section_id
    where s.trainer_id = trainer and f.id <> file_id
  ), 0) > 150 * 1048576::bigint then
    raise exception 'Vos fichiers atteignent 150 Mo. Supprimez-en avant d''en ajouter.'
      using errcode = 'P0001';
  end if;
  -- 800 Mo sur 1 Go : le reste sert aux documents des formations.
  if bytes - already + coalesce((
    select sum((metadata ->> 'size')::bigint) from storage.objects
  ), 0) > 800 * 1048576::bigint then
    raise exception 'L''espace de la médiathèque est plein. Prévenez l''administrateur.'
      using errcode = 'P0001';
  end if;
end;
$$;

-- Fichier désigné par son chemin, ou null si le chemin est autre.
create function private.library_file_id(path text) returns uuid
language sql immutable set search_path = ''
as $$
  select case when path ~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}\.[a-z0-9]{3,4}$'
              then split_part(path, '.', 1)::uuid end;
$$;

-- Vrai si plus aucune ligne ne correspond à ce fichier.
create function private.is_library_orphan(path text) returns boolean
language sql stable security definer set search_path = ''
as $$
  select not exists (select 1 from public.library_files
    where id = private.library_file_id(path));
$$;

-- Le compte effacé d'un formateur emporte sa médiathèque. Ses fichiers sont
-- ensuite retirés de Storage par l'administrateur (`library_orphans`).
create function private.forget_library() returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  delete from public.library_files where section_id in
    (select id from public.library_sections where trainer_id = old.id);
  delete from public.library_folders where section_id in
    (select id from public.library_sections where trainer_id = old.id);
  delete from public.library_sections where trainer_id = old.id;
  return old;
end;
$$;
create trigger profiles_forget_library
  before delete on public.profiles
  for each row execute function private.forget_library();

-- ----------------------------------------- Fonctions appelées par l'appli

-- Formateurs dont la personne lit la médiathèque.
create function public.library_trainers() returns table (id uuid, name text)
language sql stable security definer set search_path = ''
as $$
  select p.id, coalesce(p.trainer_name, p.name) from public.profiles p
  where exists (select 1 from public.library_sections s where s.trainer_id = p.id)
    and (p.id = (select auth.uid()) or private.follows_trainer(p.id))
  order by 2;
$$;

-- Fichiers de Storage restés sans ligne, à effacer par l'administrateur.
create function public.library_orphans() returns setof text
language sql stable security definer set search_path = ''
as $$
  select o.name from storage.objects o
  where o.bucket_id = 'mediatheque' and private.is_admin()
    and private.is_library_orphan(o.name)
  limit 100;
$$;

-- Déclare un fichier avant son envoi. Celui d'un candidat est une proposition.
create function public.add_library_file(
  file_id uuid, target_section uuid, file_title text, file_extension text,
  bytes bigint, target_folder uuid default null, file_message text default ''
) returns void
language plpgsql security definer set search_path = ''
as $$
declare
  me public.profiles;
  manager boolean := private.manages_section(target_section);
begin
  -- Un ajout à la fois : les limites ne se contournent pas par envois groupés.
  select * into me from public.profiles where id = auth.uid() for update;
  if not found then
    raise exception 'Connexion requise.' using errcode = '42501';
  end if;
  if not manager then
    if me.role <> 'CANDIDAT' or not exists (select 1 from public.library_sections
        where id = target_section and trainer_id is null) then
      raise exception 'Réservé à la personne qui gère cette médiathèque.'
        using errcode = '42501';
    end if;
    if (select count(*) from public.library_files
        where owner_id = me.id and status = 'PENDING') >= 5 then
      raise exception 'Vous avez déjà 5 propositions en attente.' using errcode = 'P0001';
    end if;
  end if;
  perform private.check_library_space(file_id, target_section, file_extension, bytes, 0);

  insert into public.library_files (id, section_id, folder_id, title, extension,
    size_bytes, owner_id, status, message)
  values (file_id, target_section, target_folder, btrim(file_title), file_extension,
    bytes, me.id, case when manager then 'ACCEPTED' else 'PENDING' end,
    case when manager then '' else btrim(coalesce(file_message, '')) end);
end;
$$;

-- Termine l'envoi, avec la taille réellement reçue.
create function public.confirm_library_file(file_id uuid) returns void
language plpgsql security definer set search_path = ''
as $$
declare
  file public.library_files;
  received bigint;
begin
  select * into file from public.library_files
  where id = file_id and owner_id = auth.uid() and not ready for update;
  if not found then
    raise exception 'Fichier introuvable.' using errcode = 'P0002';
  end if;
  select (metadata ->> 'size')::bigint into received from storage.objects
  where bucket_id = 'mediatheque' and name = file.id || '.' || file.extension;
  if coalesce(received, 0) = 0 then
    raise exception 'Le fichier n''est pas arrivé. Recommencez l''envoi.' using errcode = 'P0001';
  end if;
  perform private.check_library_space(file.id, file.section_id, file.extension, received, received);
  update public.library_files set ready = true, size_bytes = received where id = file.id;
end;
$$;

-- Accepte ou refuse une proposition, au besoin en la changeant de place.
create function public.review_library_file(
  file_id uuid, approved boolean, new_section uuid default null,
  new_folder uuid default null, decision_note text default ''
) returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if not private.is_admin() then
    raise exception 'Réservé à l''administrateur.' using errcode = '42501';
  end if;
  if new_section is not null and not exists (select 1 from public.library_sections
      where id = new_section and trainer_id is null) then
    raise exception 'Cette rubrique n''existe plus.' using errcode = 'P0002';
  end if;
  update public.library_files
  set status = case when approved then 'ACCEPTED' else 'REFUSED' end,
      section_id = coalesce(new_section, section_id),
      folder_id = case when new_section is null then folder_id else new_folder end,
      answer = btrim(coalesce(decision_note, '')),
      reviewed_at = now()
  where id = file_id and status = 'PENDING' and ready;
  if not found then
    raise exception 'Cette proposition n''est plus en attente.' using errcode = 'P0002';
  end if;
end;
$$;

-- ------------------------------------------------------------------- Droits

alter table public.library_sections enable row level security;
alter table public.library_folders enable row level security;
alter table public.library_files enable row level security;
revoke all on public.library_sections, public.library_folders, public.library_files
  from public, anon, authenticated;
grant select, delete on public.library_sections, public.library_folders,
  public.library_files to authenticated;
-- Ni le propriétaire, ni l'état, ni la taille ne peuvent être écrits.
grant insert (name, position, trainer_id), update (name, position)
  on public.library_sections to authenticated;
grant insert (section_id, name), update (name)
  on public.library_folders to authenticated;
grant update (title, section_id, folder_id) on public.library_files to authenticated;

create policy library_sections_select on public.library_sections
  for select to authenticated
  using (trainer_id is null or trainer_id = (select auth.uid())
         or private.follows_trainer(trainer_id));
create policy library_sections_insert on public.library_sections
  for insert to authenticated with check (private.manages_library(trainer_id));
create policy library_sections_update on public.library_sections
  for update to authenticated using (private.manages_library(trainer_id));
create policy library_sections_delete on public.library_sections
  for delete to authenticated using (private.manages_library(trainer_id));

-- Lire une rubrique donne le droit de lire ses dossiers et ses fichiers
-- publiés : `library_sections` est lue ici avec les droits de la personne.
create policy library_folders_select on public.library_folders
  for select to authenticated
  using (section_id in (select id from public.library_sections));
create policy library_folders_insert on public.library_folders
  for insert to authenticated with check (private.manages_section(section_id));
create policy library_folders_update on public.library_folders
  for update to authenticated using (private.manages_section(section_id));
create policy library_folders_delete on public.library_folders
  for delete to authenticated using (private.manages_section(section_id));

create policy library_files_select on public.library_files
  for select to authenticated
  using (owner_id = (select auth.uid())
         or (ready and status = 'ACCEPTED'
             and section_id in (select id from public.library_sections))
         or private.manages_section(section_id));
-- Vaut aussi pour la rubrique d'arrivée d'un fichier déplacé.
create policy library_files_update on public.library_files
  for update to authenticated using (private.manages_section(section_id));
-- Un candidat n'efface qu'un envoi resté inachevé.
create policy library_files_delete on public.library_files
  for delete to authenticated
  using (private.manages_section(section_id)
         or (owner_id = (select auth.uid()) and not ready));

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('mediatheque', 'mediatheque', false, 26214400, array[
  'application/pdf', 'application/msword', 'application/vnd.ms-excel',
  'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'image/jpeg', 'image/png', 'audio/mpeg', 'audio/mp4', 'audio/ogg', 'audio/wav',
  'video/mp4', 'video/webm', 'video/quicktime']);

-- Le fichier suit sa ligne : `library_files` est lue avec les droits de la
-- personne, donc avec les règles ci-dessus.
create policy mediatheque_files_select on storage.objects
  for select to authenticated
  using (bucket_id = 'mediatheque' and (exists (
    select 1 from public.library_files f
    where f.id = private.library_file_id(storage.objects.name)
      and storage.objects.name = f.id || '.' || f.extension)
    or ((select private.is_admin()) and private.is_library_orphan(name))));
create policy mediatheque_files_insert on storage.objects
  for insert to authenticated
  with check (bucket_id = 'mediatheque' and exists (
    select 1 from public.library_files f
    where f.id = private.library_file_id(storage.objects.name)
      and storage.objects.name = f.id || '.' || f.extension
      and f.owner_id = (select auth.uid()) and not f.ready));
create policy mediatheque_files_delete on storage.objects
  for delete to authenticated
  using (bucket_id = 'mediatheque' and (exists (
    select 1 from public.library_files f
    where f.id = private.library_file_id(storage.objects.name)
      and (private.manages_section(f.section_id)
           or (f.owner_id = (select auth.uid()) and not f.ready)))
    or ((select private.is_admin()) and private.is_library_orphan(name))));

revoke all on function
  private.follows_trainer(uuid),
  private.manages_library(uuid),
  private.manages_section(uuid),
  private.library_max_bytes(text, boolean),
  private.check_library_space(uuid, uuid, text, bigint, bigint),
  private.library_file_id(text),
  private.is_library_orphan(text),
  private.forget_library()
  from public, anon, authenticated;
grant execute on function
  private.follows_trainer(uuid),
  private.manages_library(uuid),
  private.manages_section(uuid),
  private.library_file_id(text),
  private.is_library_orphan(text)
  to authenticated;
revoke all on function
  public.library_trainers(),
  public.library_orphans(),
  public.add_library_file(uuid, uuid, text, text, bigint, uuid, text),
  public.confirm_library_file(uuid),
  public.review_library_file(uuid, boolean, uuid, uuid, text)
  from public, anon;
grant execute on function
  public.library_trainers(),
  public.library_orphans(),
  public.add_library_file(uuid, uuid, text, text, bigint, uuid, text),
  public.confirm_library_file(uuid),
  public.review_library_file(uuid, boolean, uuid, uuid, text)
  to authenticated;

-- -------------------------------------------------- Rubriques communes

insert into public.library_sections (name, position)
select name, rank from unnest(array[
  'Lois', 'Ordonnances', 'Décrets', 'Arrêtés', 'Circulaires', 'Photos', 'Modules',
  'Notes de service', 'PV validés', 'Vidéos', 'Audio', 'Formations'
]) with ordinality as start (name, rank);
