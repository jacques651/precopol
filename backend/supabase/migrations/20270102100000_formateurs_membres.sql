-- PRECO-POL · liste publique des formateurs, demandes d'association, membres.
--
-- L'association à un formateur s'ajoute aux inscriptions par formation : elle
-- n'ouvre l'accès à aucune session.

-- ------------------------------------------ Renseignements de la demande

-- `experience` n'est lu que par l'auteur et l'administrateur. Les autres
-- renseignements deviennent la fiche publique une fois la demande validée.
alter table public.trainer_applications
  add column city       text not null default '' check (char_length(city) <= 80),
  add column specialties text not null default '' check (char_length(specialties) <= 200),
  add column bio        text not null default '' check (char_length(bio) <= 600),
  add column phone      text not null default '' check (char_length(phone) <= 30),
  add column show_phone boolean not null default false,
  add column listed     boolean not null default false,
  add column experience text not null default '' check (char_length(experience) <= 1000);
grant insert (city, specialties, bio, phone, show_phone, listed, experience)
  on public.trainer_applications to authenticated;

-- ---------------------------------------------------------------- Tables

create table public.trainer_cards (
  trainer_id  uuid primary key references public.profiles (id) on delete cascade,
  city        text not null default '' check (char_length(city) <= 80),
  specialties text not null default '' check (char_length(specialties) <= 200),
  bio         text not null default '' check (char_length(bio) <= 600),
  phone       text not null default '' check (char_length(phone) <= 30),
  show_phone  boolean not null default false,
  listed      boolean not null default false
);

create table public.trainer_links (
  id           uuid primary key default gen_random_uuid(),
  trainer_id   uuid not null references public.profiles (id) on delete cascade,
  candidate_id uuid not null references public.profiles (id) on delete cascade,
  message      text not null default '' check (char_length(message) <= 300),
  status       text not null default 'PENDING'
               check (status in ('PENDING', 'ACCEPTED', 'REFUSED')),
  requested_at timestamptz not null default now(),
  reviewed_at  timestamptz,
  unique (trainer_id, candidate_id),
  check (trainer_id <> candidate_id)
);
create index trainer_links_candidate_idx on public.trainer_links (candidate_id);

-- Aucun accès direct : tout passe par les fonctions ci-dessous.
alter table public.trainer_cards enable row level security;
alter table public.trainer_links enable row level security;
revoke all on public.trainer_cards, public.trainer_links
  from public, anon, authenticated;

-- ------------------------------------------------------------ Automatismes

create function private.publish_trainer_card() returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.trainer_cards
    (trainer_id, city, specialties, bio, phone, show_phone, listed)
  values (new.user_id, new.city, new.specialties, new.bio, new.phone,
    new.show_phone, new.listed)
  on conflict (trainer_id) do update set
    city = excluded.city, specialties = excluded.specialties,
    bio = excluded.bio, phone = excluded.phone,
    show_phone = excluded.show_phone, listed = excluded.listed;
  return new;
end;
$$;
create trigger trainer_applications_publish
  after update of status on public.trainer_applications
  for each row when (new.status = 'APPROVED' and old.status <> 'APPROVED')
  execute function private.publish_trainer_card();

-- L'accès retiré à un formateur efface sa fiche et ses associations.
create function private.forget_trainer() returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  delete from public.trainer_cards where trainer_id = new.id;
  delete from public.trainer_links where trainer_id = new.id;
  return new;
end;
$$;
create trigger profiles_forget_trainer
  after update of role on public.profiles
  for each row when (new.role = 'CANDIDAT' and old.role <> 'CANDIDAT')
  execute function private.forget_trainer();

-- --------------------------------------------------------- Fiche publique

-- Lisible sans compte : seulement ce que le formateur accepte de montrer.
create function public.public_trainers() returns table (
  id uuid, name text, city text, specialties text, bio text, phone text
)
language sql stable security definer set search_path = ''
as $$
  select p.id, coalesce(p.trainer_name, p.name), c.city, c.specialties, c.bio,
    case when c.show_phone then c.phone else '' end
  from public.trainer_cards c
  join public.profiles p on p.id = c.trainer_id
  where c.listed and p.role in ('FORMATEUR', 'ADMIN')
  order by 2
  limit 500;
$$;

create function public.my_trainer_card() returns table (
  id uuid, name text, city text, specialties text, bio text, phone text,
  show_phone boolean, listed boolean
)
language sql stable security definer set search_path = ''
as $$
  select p.id, coalesce(p.trainer_name, p.name), coalesce(c.city, ''),
    coalesce(c.specialties, ''), coalesce(c.bio, ''), coalesce(c.phone, ''),
    coalesce(c.show_phone, false), coalesce(c.listed, false)
  from public.profiles p
  left join public.trainer_cards c on c.trainer_id = p.id
  where p.id = (select auth.uid()) and p.role in ('FORMATEUR', 'ADMIN');
$$;

create function public.save_my_trainer_card(card jsonb) returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if not private.is_trainer() then
    raise exception 'Réservé aux formateurs.' using errcode = '42501';
  end if;
  insert into public.trainer_cards
    (trainer_id, city, specialties, bio, phone, show_phone, listed)
  values (auth.uid(),
    btrim(coalesce(card ->> 'city', '')),
    btrim(coalesce(card ->> 'specialties', '')),
    btrim(coalesce(card ->> 'bio', '')),
    btrim(coalesce(card ->> 'phone', '')),
    coalesce((card ->> 'show_phone')::boolean, false),
    coalesce((card ->> 'listed')::boolean, false))
  on conflict (trainer_id) do update set
    city = excluded.city, specialties = excluded.specialties,
    bio = excluded.bio, phone = excluded.phone,
    show_phone = excluded.show_phone, listed = excluded.listed;
end;
$$;

-- ----------------------------------------------------------- Associations

create function public.request_trainer_link(
  target_trainer uuid, link_message text default ''
) returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  link public.trainer_links;
begin
  -- Une demande à la fois : la limite ne se contourne pas par envois simultanés.
  perform 1 from public.profiles where id = auth.uid() for update;
  if not found then
    raise exception 'Connexion requise.' using errcode = '42501';
  end if;
  if target_trainer = auth.uid() then
    raise exception 'Vous ne pouvez pas vous associer à vous-même.' using errcode = 'P0001';
  end if;
  if not exists (
    select 1 from public.trainer_cards c
    where c.trainer_id = target_trainer and c.listed
      and private.is_staff(c.trainer_id)
  ) then
    raise exception 'Ce formateur n''est plus dans la liste.' using errcode = 'P0002';
  end if;

  select * into link from public.trainer_links
  where trainer_id = target_trainer and candidate_id = auth.uid() for update;
  if link.status = 'PENDING' then
    raise exception 'Votre demande est déjà en attente.' using errcode = 'P0001';
  elsif link.status = 'ACCEPTED' then
    raise exception 'Vous êtes déjà membre chez ce formateur.' using errcode = 'P0001';
  elsif link.reviewed_at > now() - interval '7 days' then
    raise exception 'Vous pourrez renvoyer une demande à ce formateur une semaine après sa réponse.'
      using errcode = 'P0001';
  end if;
  if (select count(*) from public.trainer_links
      where candidate_id = auth.uid() and status = 'PENDING') >= 10 then
    raise exception 'Vous avez déjà 10 demandes en attente.' using errcode = 'P0001';
  end if;

  insert into public.trainer_links (trainer_id, candidate_id, message)
  values (target_trainer, auth.uid(), left(btrim(coalesce(link_message, '')), 300))
  on conflict (trainer_id, candidate_id) do update set
    message = excluded.message, status = 'PENDING',
    requested_at = now(), reviewed_at = null
  returning * into link;
  return link.id;
end;
$$;

create function public.review_trainer_link(target_link uuid, approved boolean)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if not private.is_trainer() then
    raise exception 'Réservé aux formateurs.' using errcode = '42501';
  end if;
  update public.trainer_links
  set status = case when approved then 'ACCEPTED' else 'REFUSED' end,
      reviewed_at = now()
  where id = target_link and trainer_id = auth.uid() and status = 'PENDING';
  if not found then
    raise exception 'Cette demande n''est plus en attente.' using errcode = 'P0002';
  end if;
end;
$$;

-- Le candidat annule sa demande ou quitte ; le formateur retire un membre.
create function public.end_trainer_link(target_link uuid) returns void
language plpgsql security definer set search_path = ''
as $$
begin
  delete from public.trainer_links
  where id = target_link and candidate_id = auth.uid() and status <> 'REFUSED';
  if found then return; end if;
  -- Gardée comme refusée : la personne ne redemande pas aussitôt.
  update public.trainer_links set status = 'REFUSED', reviewed_at = now()
  where id = target_link and trainer_id = auth.uid() and status = 'ACCEPTED';
  if not found then
    raise exception 'Cette association n''existe plus.' using errcode = 'P0002';
  end if;
end;
$$;

create function public.my_trainers() returns table (
  id uuid, trainer_id uuid, name text, city text, phone text, status text,
  requested_at timestamptz
)
language sql stable security definer set search_path = ''
as $$
  select l.id, l.trainer_id, coalesce(p.trainer_name, p.name),
    coalesce(c.city, ''),
    case when c.show_phone then c.phone else '' end, l.status, l.requested_at
  from public.trainer_links l
  join public.profiles p on p.id = l.trainer_id
  left join public.trainer_cards c on c.trainer_id = l.trainer_id
  where l.candidate_id = (select auth.uid())
  order by l.requested_at desc;
$$;

-- Le formateur ne voit ni l'adresse e-mail ni les résultats de ses membres.
create function public.my_members() returns table (
  id uuid, name text, cycle text, concours_type text, message text,
  status text, requested_at timestamptz
)
language sql stable security definer set search_path = ''
as $$
  select l.id, p.name, p.cycle, p.concours_type, l.message, l.status, l.requested_at
  from public.trainer_links l
  join public.profiles p on p.id = l.candidate_id
  where l.trainer_id = (select auth.uid()) and l.status <> 'REFUSED'
    and private.is_trainer()
  order by l.status desc, l.requested_at desc;
$$;

-- ------------------------------------------------------------------- Droits

revoke all on function private.publish_trainer_card(), private.forget_trainer()
  from public, anon, authenticated;
revoke all on function
  public.public_trainers(),
  public.my_trainer_card(),
  public.save_my_trainer_card(jsonb),
  public.request_trainer_link(uuid, text),
  public.review_trainer_link(uuid, boolean),
  public.end_trainer_link(uuid),
  public.my_trainers(),
  public.my_members()
  from public, anon;
grant execute on function public.public_trainers() to anon;
grant execute on function
  public.public_trainers(),
  public.my_trainer_card(),
  public.save_my_trainer_card(jsonb),
  public.request_trainer_link(uuid, text),
  public.review_trainer_link(uuid, boolean),
  public.end_trainer_link(uuid),
  public.my_trainers(),
  public.my_members()
  to authenticated;
