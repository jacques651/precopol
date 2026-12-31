-- PRECO-PN · étape 2 : sessions des formateurs et demandes des candidats.
--
-- L'application lit ces tables, mais n'y écrit que par les fonctions
-- ci-dessous : elles vérifient qui agit et si l'action est possible.

create table public.training_sessions (
  id            uuid primary key default gen_random_uuid(),
  trainer_id    uuid not null references public.profiles (id) on delete cascade,
  code          text not null unique,
  name          text not null check (char_length(btrim(name)) between 1 and 160),
  concours_type text not null check (concours_type in ('PRO', 'DIRECT')),
  cycle         text check (cycle in ('SOUS_OFFICIER', 'OFFICIER', 'COMMISSAIRE')),
  fee_amount    numeric(12, 2) not null default 0
                check (fee_amount between 0 and 100000000),
  status        text not null default 'DRAFT'
                check (status in ('DRAFT', 'OPEN', 'ACTIVE', 'CLOSED', 'ARCHIVED')),
  created_at    timestamptz not null default now()
);
create index training_sessions_trainer_idx on public.training_sessions (trainer_id);

create table public.training_enrollments (
  id              uuid primary key default gen_random_uuid(),
  session_id      uuid not null
                  references public.training_sessions (id) on delete cascade,
  candidate_id    uuid not null references public.profiles (id) on delete cascade,
  -- Copie faite à la demande : le formateur ne voit pas les profils.
  candidate_name  text not null,
  candidate_cycle text,
  candidate_type  text,
  status          text not null default 'PENDING'
                  check (status in ('PENDING', 'APPROVED', 'REFUSED', 'CANCELLED')),
  access          text not null default 'LOCKED'
                  check (access in ('LOCKED', 'ACTIVE', 'READ_ONLY')),
  requested_at    timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  unique (session_id, candidate_id)
);
create index training_enrollments_candidate_idx
  on public.training_enrollments (candidate_id);

create trigger training_enrollments_touch_updated_at
  before update on public.training_enrollments
  for each row execute function private.touch_updated_at();

-- ------------------------------------------------------- Fonctions internes

create function private.is_trainer() returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.profiles
    where id = (select auth.uid()) and role in ('FORMATEUR', 'ADMIN')
  );
$$;

-- SECURITY DEFINER : sans cela, les règles des deux tables s'appelleraient
-- l'une l'autre sans fin.
create function private.leads_session(target uuid) returns boolean
language sql stable security definer set search_path = ''
as $$
  select private.is_admin() or (private.is_trainer() and exists (
    select 1 from public.training_sessions
    where id = target and trainer_id = (select auth.uid())
  ));
$$;

create function private.follows_session(target uuid) returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.training_enrollments
    where session_id = target and candidate_id = (select auth.uid())
  );
$$;

create function private.require_leader(target uuid) returns public.training_sessions
language plpgsql security definer set search_path = ''
as $$
declare
  found_session public.training_sessions;
begin
  if not private.leads_session(target) then
    raise exception 'Réservé au formateur de cette session.' using errcode = '42501';
  end if;
  select * into found_session from public.training_sessions
  where id = target for update;
  if not found then
    raise exception 'Session introuvable.' using errcode = 'P0002';
  end if;
  return found_session;
end;
$$;

-- ----------------------------------------- Fonctions appelées par l'appli

create function public.create_training_session(
  session_name text, session_type text, session_cycle text, session_fee numeric
) returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  -- Sans I, L, O, 0 ni 1, faciles à confondre en recopiant un code.
  letters constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  bytes bytea;
  block text;
  new_id uuid;
begin
  if not private.is_trainer() then
    raise exception 'Réservé aux formateurs.' using errcode = '42501';
  end if;
  loop
    bytes := decode(replace(gen_random_uuid()::text, '-', ''), 'hex');
    -- Les octets 6 et 8 d'un UUID ne sont pas entièrement aléatoires.
    select string_agg(substr(letters, 1 + get_byte(bytes, i) % 31, 1), '')
      into block from unnest(array[0, 1, 2, 3, 4, 5, 10, 11]) as i;
    insert into public.training_sessions
      (trainer_id, code, name, concours_type, cycle, fee_amount)
    values (auth.uid(), 'FORM-' || left(block, 4) || '-' || right(block, 4),
      btrim(session_name), session_type, session_cycle, coalesce(session_fee, 0))
    on conflict (code) do nothing
    returning id into new_id;
    exit when new_id is not null;
  end loop;
  return new_id;
end;
$$;

create function public.set_training_session_status(target_session uuid, next_status text)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  current_session public.training_sessions := private.require_leader(target_session);
begin
  if current_session.status = next_status then
    return;
  end if;
  if (current_session.status, next_status) not in (
    ('DRAFT', 'OPEN'), ('DRAFT', 'ARCHIVED'),
    ('OPEN', 'ACTIVE'), ('OPEN', 'DRAFT'), ('OPEN', 'ARCHIVED'),
    ('ACTIVE', 'CLOSED'), ('CLOSED', 'ARCHIVED')
  ) then
    raise exception 'Ce changement d''état n''est pas possible.' using errcode = 'P0001';
  end if;
  update public.training_sessions set status = next_status
  where id = target_session;
  if next_status in ('CLOSED', 'ARCHIVED') then
    update public.training_enrollments set access = 'READ_ONLY'
    where session_id = target_session and status = 'APPROVED';
  end if;
end;
$$;

create function public.request_training_enrollment(session_code text) returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  me public.profiles;
  target public.training_sessions;
  enrollment_id uuid;
begin
  select * into me from public.profiles where id = auth.uid();
  if not found then
    raise exception 'Connexion requise.' using errcode = '42501';
  end if;
  select * into target from public.training_sessions
  where code = upper(btrim(session_code)) for share;
  -- Même réponse pour un brouillon : il n'est pas encore annoncé.
  if not found or target.status = 'DRAFT' then
    raise exception 'Code introuvable.' using errcode = 'P0002';
  end if;
  if target.status <> 'OPEN' then
    raise exception 'Cette session n''accepte plus de nouvelles demandes.'
      using errcode = 'P0001';
  end if;
  if target.concours_type <> me.concours_type
     or (target.cycle is not null and target.cycle <> me.cycle) then
    raise exception 'Cette session ne correspond pas à votre concours ou cycle.'
      using errcode = 'P0001';
  end if;

  insert into public.training_enrollments as existing
    (session_id, candidate_id, candidate_name, candidate_cycle, candidate_type)
  values (target.id, me.id, me.name, me.cycle, me.concours_type)
  on conflict (session_id, candidate_id) do update
    set status = 'PENDING', access = 'LOCKED', requested_at = now(),
        candidate_name = excluded.candidate_name
    where existing.status in ('REFUSED', 'CANCELLED')
  returning id into enrollment_id;
  if enrollment_id is null then
    raise exception 'Vous avez déjà une demande pour cette session.'
      using errcode = 'P0001';
  end if;
  return enrollment_id;
end;
$$;

create function public.cancel_training_enrollment(target_enrollment uuid) returns void
language plpgsql security definer set search_path = ''
as $$
begin
  update public.training_enrollments
  set status = 'CANCELLED', access = 'LOCKED'
  where id = target_enrollment and candidate_id = auth.uid()
    and status = 'PENDING';
  if not found then
    raise exception 'Cette demande a déjà été traitée.' using errcode = 'P0001';
  end if;
end;
$$;

-- `opens_access` : faux tant que les frais de la session ne sont pas réglés.
create function public.review_training_enrollment(
  target_enrollment uuid, approved boolean, opens_access boolean
) returns void
language plpgsql security definer set search_path = ''
as $$
declare
  target public.training_enrollments;
begin
  select * into target from public.training_enrollments
  where id = target_enrollment;
  perform private.require_leader(target.session_id);
  select * into target from public.training_enrollments
  where id = target_enrollment for update;
  -- Une inscription validée peut encore être retirée.
  if not found or target.status in ('REFUSED', 'CANCELLED')
     or (approved and target.status <> 'PENDING') then
    raise exception 'Cette demande a déjà été traitée.' using errcode = 'P0001';
  end if;
  update public.training_enrollments
  set status = case when approved then 'APPROVED' else 'REFUSED' end,
      access = case when approved and opens_access then 'ACTIVE' else 'LOCKED' end
  where id = target_enrollment;
end;
$$;

create function public.set_training_access(target_enrollment uuid, opens_access boolean)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  target public.training_enrollments;
  parent public.training_sessions;
begin
  select * into target from public.training_enrollments where id = target_enrollment;
  parent := private.require_leader(target.session_id);
  -- Session terminée : l'accès reste en lecture seule.
  if parent.status in ('CLOSED', 'ARCHIVED') then
    return;
  end if;
  update public.training_enrollments
  set access = case when opens_access then 'ACTIVE' else 'LOCKED' end
  where id = target_enrollment and status = 'APPROVED';
end;
$$;

-- ------------------------------------------------------------------- Droits

alter table public.training_sessions enable row level security;
alter table public.training_enrollments enable row level security;
revoke all on public.training_sessions, public.training_enrollments
  from public, anon, authenticated;
grant select on public.training_sessions, public.training_enrollments to authenticated;

create policy training_sessions_select on public.training_sessions
  for select to authenticated
  using (trainer_id = (select auth.uid()) or (select private.is_admin())
         or private.follows_session(id));
create policy training_enrollments_select on public.training_enrollments
  for select to authenticated
  using (candidate_id = (select auth.uid()) or private.leads_session(session_id));

revoke all on function private.is_trainer(), private.leads_session(uuid),
  private.follows_session(uuid), private.require_leader(uuid)
  from public, anon, authenticated;
grant execute on function private.is_trainer(), private.leads_session(uuid),
  private.follows_session(uuid) to authenticated;

revoke all on function
  public.create_training_session(text, text, text, numeric),
  public.set_training_session_status(uuid, text),
  public.request_training_enrollment(text),
  public.cancel_training_enrollment(uuid),
  public.review_training_enrollment(uuid, boolean, boolean),
  public.set_training_access(uuid, boolean)
  from public, anon;
grant execute on function
  public.create_training_session(text, text, text, numeric),
  public.set_training_session_status(uuid, text),
  public.request_training_enrollment(text),
  public.cancel_training_enrollment(uuid),
  public.review_training_enrollment(uuid, boolean, boolean),
  public.set_training_access(uuid, boolean)
  to authenticated;
