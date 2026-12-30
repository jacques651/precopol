-- PRECO-PN · étape 1 : comptes, rôles et demandes d'accès formateur.
--
-- Règle générale : chaque table est fermée par défaut. Le rôle d'un compte ne
-- se modifie que par les fonctions réservées à l'administrateur, jamais
-- depuis les informations envoyées par l'application.

-- ------------------------------------------------------------------ Profils

create table public.profiles (
  id            uuid primary key references auth.users (id) on delete cascade,
  name          text not null default 'Candidat'
                check (char_length(btrim(name)) between 1 and 120),
  cycle         text not null default 'OFFICIER'
                check (cycle in ('SOUS_OFFICIER', 'OFFICIER', 'COMMISSAIRE')),
  concours_type text not null default 'PRO'
                check (concours_type in ('PRO', 'DIRECT')),
  role          text not null default 'CANDIDAT'
                check (role in ('CANDIDAT', 'FORMATEUR', 'ADMIN')),
  trainer_name  text check (char_length(btrim(trainer_name)) between 1 and 120),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

create index profiles_role_idx on public.profiles (role) where role <> 'CANDIDAT';

-- ------------------------------------------------------- Demandes formateur

create table public.trainer_applications (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null default auth.uid()
               references public.profiles (id) on delete cascade,
  display_name text not null
               check (char_length(btrim(display_name)) between 1 and 120),
  status       text not null default 'PENDING'
               check (status in ('PENDING', 'APPROVED', 'REFUSED', 'REVOKED')),
  note         text check (char_length(note) <= 500),
  requested_at timestamptz not null default now(),
  reviewed_at  timestamptz,
  reviewed_by  uuid references public.profiles (id) on delete set null
);

create unique index trainer_applications_one_pending_idx
  on public.trainer_applications (user_id) where status = 'PENDING';
create index trainer_applications_user_idx
  on public.trainer_applications (user_id, requested_at desc);
create index trainer_applications_status_idx
  on public.trainer_applications (status, requested_at);

-- ------------------------------------------------------- Fonctions internes

create schema if not exists private;
revoke all on schema private from public, anon;
grant usage on schema private to authenticated;

-- SECURITY DEFINER : lit le rôle sans repasser par les règles de `profiles`,
-- qui appellent elles-mêmes cette fonction.
create function private.is_admin() returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.profiles
    where id = (select auth.uid()) and role = 'ADMIN'
  );
$$;

create function private.handle_new_user() returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
  meta jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  wanted_name text := left(btrim(coalesce(meta ->> 'name', '')), 120);
begin
  -- Le rôle n'est volontairement jamais lu ici : ces informations sont
  -- choisies par la personne qui s'inscrit.
  insert into public.profiles (id, name, cycle, concours_type)
  values (
    new.id,
    case when wanted_name = '' then 'Candidat' else wanted_name end,
    case when meta ->> 'cycle' in ('SOUS_OFFICIER', 'OFFICIER', 'COMMISSAIRE')
      then meta ->> 'cycle' else 'OFFICIER' end,
    case when meta ->> 'concours_type' in ('PRO', 'DIRECT')
      then meta ->> 'concours_type' else 'PRO' end
  );
  return new;
end;
$$;

create function private.touch_updated_at() returns trigger
language plpgsql set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function private.handle_new_user();

create trigger profiles_touch_updated_at
  before update on public.profiles
  for each row execute function private.touch_updated_at();

-- ----------------------------------------- Fonctions appelées par l'appli

create function public.review_trainer_application(
  application_id uuid, approved boolean, decision_note text default null
) returns void
language plpgsql security definer set search_path = ''
as $$
declare
  application public.trainer_applications;
begin
  if not private.is_admin() then
    raise exception 'Réservé à l''administrateur.' using errcode = '42501';
  end if;

  select * into application from public.trainer_applications
  where id = application_id for update;
  if not found then
    raise exception 'Demande introuvable.' using errcode = 'P0002';
  end if;
  if application.status <> 'PENDING' then
    raise exception 'Cette demande a déjà été traitée.' using errcode = 'P0001';
  end if;

  update public.trainer_applications
  set status = case when approved then 'APPROVED' else 'REFUSED' end,
      note = nullif(btrim(decision_note), ''),
      reviewed_at = now(),
      reviewed_by = auth.uid()
  where id = application_id;

  if approved then
    update public.profiles
    set trainer_name = btrim(application.display_name),
        role = case when role = 'ADMIN' then role else 'FORMATEUR' end
    where id = application.user_id;
  end if;
end;
$$;

create function public.revoke_trainer(target_user uuid) returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if not private.is_admin() then
    raise exception 'Réservé à l''administrateur.' using errcode = '42501';
  end if;

  update public.profiles set role = 'CANDIDAT', trainer_name = null
  where id = target_user and role = 'FORMATEUR';
  if not found then
    raise exception 'Formateur introuvable.' using errcode = 'P0002';
  end if;

  update public.trainer_applications set status = 'REVOKED'
  where user_id = target_user and status = 'APPROVED';
end;
$$;

-- Suppression du compte par son propriétaire (exigée par Google Play).
create function public.delete_my_account() returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'Connexion requise.' using errcode = '42501';
  end if;
  if private.is_admin() then
    raise exception 'Un compte administrateur ne peut pas être supprimé depuis l''application.'
      using errcode = 'P0001';
  end if;
  delete from auth.users where id = auth.uid();
end;
$$;

-- ------------------------------------------------------------------- Droits

alter table public.profiles enable row level security;
alter table public.trainer_applications enable row level security;

revoke all on public.profiles, public.trainer_applications
  from public, anon, authenticated;
grant select on public.profiles, public.trainer_applications to authenticated;
-- Colonnes limitées : ni le rôle ni le statut ne peuvent être écrits.
grant update (name, cycle, concours_type) on public.profiles to authenticated;
grant insert (display_name) on public.trainer_applications to authenticated;

create policy profiles_select on public.profiles
  for select to authenticated
  using (id = (select auth.uid()) or (select private.is_admin()));
create policy profiles_update_own on public.profiles
  for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

create policy trainer_applications_select on public.trainer_applications
  for select to authenticated
  using (user_id = (select auth.uid()) or (select private.is_admin()));
create policy trainer_applications_insert_own on public.trainer_applications
  for insert to authenticated
  with check (user_id = (select auth.uid()));

revoke all on all functions in schema private from public, anon, authenticated;
grant execute on function private.is_admin() to authenticated;

revoke all on function public.review_trainer_application(uuid, boolean, text)
  from public, anon;
revoke all on function public.revoke_trainer(uuid) from public, anon;
revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.review_trainer_application(uuid, boolean, text)
  to authenticated;
grant execute on function public.revoke_trainer(uuid) to authenticated;
grant execute on function public.delete_my_account() to authenticated;
