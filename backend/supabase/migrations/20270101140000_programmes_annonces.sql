-- PRECO-PN · étape 7 : programmes partagés et annonces des formateurs.

-- Un programme par concours et par corps, publié avec les autres contenus.
alter table public.shared_contents drop constraint shared_contents_kind_check;
alter table public.shared_contents add constraint shared_contents_kind_check
  check (kind in ('question', 'past_paper', 'knowledge', 'mock_exam', 'program'));

-- Une annonce s'affiche chez tous les candidats : l'administrateur la valide.
create table public.announcements (
  id          uuid primary key default gen_random_uuid(),
  author_id   uuid not null references public.profiles (id) on delete cascade,
  author_name text not null,
  title       text not null check (char_length(btrim(title)) between 1 and 100),
  body        text not null default '' check (char_length(body) <= 1000),
  link        text not null default ''
              check (char_length(link) <= 500 and (link = '' or link ~ '^https?://[^\s]+$')),
  active      boolean not null default true,
  status      text not null default 'PENDING'
              check (status in ('PENDING', 'PUBLISHED', 'REFUSED')),
  created_at  timestamptz not null default now()
);
create index announcements_author_idx on public.announcements (author_id);

create function private.is_staff(target_user uuid) returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.profiles
    where id = target_user and role in ('FORMATEUR', 'ADMIN'));
$$;

create function private.stamp_announcement() returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    -- Un ajout à la fois : la limite ne se contourne pas par envois groupés.
    select coalesce(trainer_name, name) into new.author_name
    from public.profiles where id = auth.uid() for update;
    new.author_id := auth.uid();
    if (select count(*) from public.announcements where author_id = new.author_id) >= 20 then
      raise exception 'Vous avez déjà 20 annonces. Supprimez-en une.' using errcode = 'P0001';
    end if;
  end if;
  -- Un texte validé puis changé doit être relu.
  if tg_op = 'INSERT' or (new.title, new.body, new.link)
      is distinct from (old.title, old.body, old.link) then
    new.status := case when private.is_admin() then 'PUBLISHED' else 'PENDING' end;
  end if;
  return new;
end;
$$;
create trigger announcements_stamp before insert or update on public.announcements
  for each row execute function private.stamp_announcement();

create function public.review_announcement(target_announcement uuid, approved boolean)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if not private.is_admin() then
    raise exception 'Réservé à l''administrateur.' using errcode = '42501';
  end if;
  update public.announcements
  set status = case when approved then 'PUBLISHED' else 'REFUSED' end
  where id = target_announcement;
  if not found then
    raise exception 'Cette annonce n''existe plus.' using errcode = 'P0002';
  end if;
end;
$$;

alter table public.announcements enable row level security;
revoke all on public.announcements from public, anon, authenticated;
grant select on public.announcements to anon, authenticated;
grant insert (title, body, link, active), update (title, body, link, active), delete
  on public.announcements to authenticated;

-- L'accès retiré à un formateur retire aussi ses annonces.
create policy announcements_select_published on public.announcements
  for select to anon, authenticated
  using (active and status = 'PUBLISHED' and private.is_staff(author_id));
create policy announcements_select_own on public.announcements
  for select to authenticated
  using (author_id = (select auth.uid()) or (select private.is_admin()));
create policy announcements_insert on public.announcements
  for insert to authenticated
  with check (author_id = (select auth.uid()) and (select private.is_trainer()));
create policy announcements_update on public.announcements
  for update to authenticated
  using (author_id = (select auth.uid()) and (select private.is_trainer()))
  with check (author_id = (select auth.uid()));
create policy announcements_delete on public.announcements
  for delete to authenticated
  using (author_id = (select auth.uid()) or (select private.is_admin()));

revoke all on function private.stamp_announcement() from public, anon, authenticated;
revoke all on function private.is_staff(uuid) from public;
grant usage on schema private to anon;
grant execute on function private.is_staff(uuid) to anon, authenticated;
revoke all on function public.review_announcement(uuid, boolean) from public, anon;
grant execute on function public.review_announcement(uuid, boolean) to authenticated;
