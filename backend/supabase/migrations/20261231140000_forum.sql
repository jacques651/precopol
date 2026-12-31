-- PRECO-PN · étape 3 : forum général et forums de session.
--
-- Une seule table pour trois sortes de messages :
--  - sujet du forum général : un titre, ni session ni sujet parent ;
--  - réponse à un sujet     : un sujet parent ;
--  - message d'une session  : une session.

create table public.forum_posts (
  id          uuid primary key default gen_random_uuid(),
  session_id  uuid references public.training_sessions (id) on delete cascade,
  parent_id   uuid references public.forum_posts (id) on delete cascade,
  author_id   uuid not null references public.profiles (id) on delete cascade,
  -- Copies faites par le serveur : on n'écrit jamais au nom d'un autre.
  author_name text not null,
  author_role text not null,
  title       text check (char_length(title) between 1 and 160),
  body        text not null check (char_length(body) between 1 and 4000),
  created_at  timestamptz not null default now(),
  check (session_id is null or parent_id is null),
  check ((title is not null) = (session_id is null and parent_id is null))
);
create index forum_posts_topics_idx on public.forum_posts (created_at desc)
  where title is not null;
create index forum_posts_parent_idx on public.forum_posts (parent_id, created_at);
create index forum_posts_session_idx on public.forum_posts (session_id, created_at);
create index forum_posts_author_idx on public.forum_posts (author_id, created_at);

create table public.forum_reports (
  post_id     uuid not null references public.forum_posts (id) on delete cascade,
  reporter_id uuid not null references public.profiles (id) on delete cascade,
  created_at  timestamptz not null default now(),
  primary key (post_id, reporter_id)
);

-- ------------------------------------------------------- Fonctions internes

create function private.can_read_session_forum(target uuid) returns boolean
language sql stable security definer set search_path = ''
as $$
  select private.leads_session(target) or exists (
    select 1 from public.training_enrollments
    where session_id = target and candidate_id = (select auth.uid())
      and status = 'APPROVED' and access <> 'LOCKED'
  );
$$;

-- Forum général : l'administrateur. Forum de session : aussi son formateur.
create function private.moderates_forum(target_session uuid) returns boolean
language sql stable security definer set search_path = ''
as $$
  select case when target_session is null then private.is_admin()
              else private.leads_session(target_session) end;
$$;

-- ----------------------------------------- Fonctions appelées par l'appli

create function public.create_forum_post(
  post_body text, post_title text default null,
  target_session uuid default null, target_parent uuid default null
) returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  me public.profiles;
  new_id uuid;
begin
  -- Le verrou empêche de dépasser la limite avec des envois simultanés.
  select * into me from public.profiles where id = auth.uid() for update;
  if not found then
    raise exception 'Connexion requise.' using errcode = '42501';
  end if;
  if char_length(btrim(coalesce(post_body, ''))) not between 1 and 4000 then
    raise exception 'Le message doit contenir de 1 à 4000 caractères.'
      using errcode = 'P0001';
  end if;
  if target_session is null and target_parent is null
     and char_length(btrim(coalesce(post_title, ''))) not between 1 and 160 then
    raise exception 'Le titre doit contenir de 1 à 160 caractères.'
      using errcode = 'P0001';
  end if;
  if target_session is not null and not (private.leads_session(target_session)
     or exists (
       select 1 from public.training_enrollments
       where session_id = target_session and candidate_id = me.id
         and status = 'APPROVED' and access = 'ACTIVE')) then
    raise exception 'Réservé aux membres actifs de cette session.'
      using errcode = '42501';
  end if;
  if target_parent is not null and not exists (
    select 1 from public.forum_posts
    where id = target_parent and title is not null
  ) then
    raise exception 'Ce sujet a été supprimé.' using errcode = 'P0002';
  end if;
  if (select count(*) from public.forum_posts
      where author_id = me.id
        and created_at > now() - interval '1 minute') >= 10 then
    raise exception 'Trop de messages d''affilée. Patientez une minute.'
      using errcode = 'P0001';
  end if;

  insert into public.forum_posts
    (session_id, parent_id, author_id, author_name, author_role, title, body)
  values (target_session, target_parent, me.id,
    case when me.role = 'FORMATEUR' then coalesce(me.trainer_name, me.name)
         else me.name end,
    me.role,
    case when target_session is null and target_parent is null
         then btrim(post_title) end,
    btrim(post_body))
  returning id into new_id;
  return new_id;
end;
$$;

create function public.delete_forum_post(target_post uuid) returns void
language plpgsql security definer set search_path = ''
as $$
declare
  target public.forum_posts;
begin
  select * into target from public.forum_posts where id = target_post;
  if not found then
    return; -- Déjà supprimé.
  end if;
  if target.author_id is distinct from auth.uid()
     and not private.moderates_forum(target.session_id) then
    raise exception 'Réservé à l''auteur et aux modérateurs.' using errcode = '42501';
  end if;
  delete from public.forum_posts where id = target_post;
end;
$$;

create function public.report_forum_post(target_post uuid) returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if not exists (select 1 from public.profiles where id = auth.uid()) then
    raise exception 'Connexion requise.' using errcode = '42501';
  end if;
  if not exists (
    select 1 from public.forum_posts p where p.id = target_post
      and (p.session_id is null or private.can_read_session_forum(p.session_id))
  ) then
    raise exception 'Ce message a été supprimé.' using errcode = 'P0002';
  end if;
  insert into public.forum_reports (post_id, reporter_id)
  values (target_post, auth.uid()) on conflict do nothing;
end;
$$;

-- Le modérateur juge le message acceptable : ses signalements sont effacés.
create function public.keep_forum_post(target_post uuid) returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if not exists (
    select 1 from public.forum_posts p
    where p.id = target_post and private.moderates_forum(p.session_id)
  ) then
    raise exception 'Réservé aux modérateurs.' using errcode = '42501';
  end if;
  delete from public.forum_reports where post_id = target_post;
end;
$$;

-- Messages signalés que l'appelant peut modérer, les plus signalés d'abord.
create function public.reported_forum_posts() returns jsonb
language sql stable security definer set search_path = ''
as $$
  select coalesce(jsonb_agg(to_jsonb(r) order by r.reports desc, r.created_at), '[]'::jsonb)
  from (
    select p.*, s.name as session_name, count(*) as reports
    from public.forum_posts p
    join public.forum_reports f on f.post_id = p.id
    left join public.training_sessions s on s.id = p.session_id
    where private.moderates_forum(p.session_id)
    group by p.id, s.name
    order by count(*) desc, p.created_at
    limit 200
  ) as r;
$$;

-- ------------------------------------------------------------------- Droits

alter table public.forum_posts enable row level security;
alter table public.forum_reports enable row level security;
revoke all on public.forum_posts, public.forum_reports
  from public, anon, authenticated;
grant select on public.forum_posts to authenticated;

create policy forum_posts_select on public.forum_posts
  for select to authenticated
  using (session_id is null or private.can_read_session_forum(session_id));

revoke all on function private.can_read_session_forum(uuid),
  private.moderates_forum(uuid) from public, anon, authenticated;
grant execute on function private.can_read_session_forum(uuid) to authenticated;

revoke all on function
  public.create_forum_post(text, text, uuid, uuid),
  public.delete_forum_post(uuid), public.report_forum_post(uuid),
  public.keep_forum_post(uuid), public.reported_forum_posts()
  from public, anon;
grant execute on function
  public.create_forum_post(text, text, uuid, uuid),
  public.delete_forum_post(uuid), public.report_forum_post(uuid),
  public.keep_forum_post(uuid), public.reported_forum_posts()
  to authenticated;
