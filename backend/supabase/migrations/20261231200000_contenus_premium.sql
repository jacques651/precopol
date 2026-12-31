-- PRECO-PN · étape 4 : contenus réservés au Premium.
--
-- L'administrateur envoie le contenu entier. La partie réservée (corrigé d'une
-- annale, énoncé et corrigé d'un examen blanc) est retirée du contenu public et
-- gardée ici, où seuls les abonnés et l'administrateur la lisent.

create table public.premium_contents (
  key     text primary key,
  payload jsonb not null
);

create function private.has_premium() returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.premium_subscriptions
    where user_id = auth.uid() and status = 'ACTIVE' and expires_at > now()
  );
$$;

create or replace function private.stamp_shared_content() returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
  reserved text[] := case new.kind
    when 'past_paper' then array['correction']
    when 'mock_exam' then array['statement', 'correction']
    else array[]::text[] end;
begin
  perform pg_advisory_xact_lock(727001);
  new.version := nextval('private.shared_contents_version_seq');
  new.updated_at := now();
  if new.deleted then
    new.payload := '{}'::jsonb;
  end if;
  if coalesce(new.payload ->> 'is_premium', '0') <> '1' then
    delete from public.premium_contents where key = new.key;
  elsif new.payload ?| reserved then
    -- Un « upsert » passe deux fois ici : la seconde fois, la partie réservée
    -- est déjà retirée et ne doit pas être effacée.
    insert into public.premium_contents (key, payload)
    select new.key, coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb)
    from jsonb_each(new.payload) as e where e.key = any (reserved)
    on conflict (key) do update set payload = excluded.payload;
    new.payload := new.payload - reserved;
  end if;
  return new;
end;
$$;

alter table public.premium_contents enable row level security;
revoke all on public.premium_contents from public, anon, authenticated;
grant select on public.premium_contents to authenticated;
create policy premium_contents_select on public.premium_contents
  for select to authenticated
  using ((select private.has_premium()) or (select private.is_admin()));

revoke all on function private.has_premium() from public, anon;
grant execute on function private.has_premium() to authenticated;
