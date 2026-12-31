-- PRECO-PN · étape 2 : contenus publiés par l'administrateur.
--
-- Les candidats sans compte les reçoivent aussi : la lecture est publique et
-- la table ne contient donc que du contenu publié, jamais de brouillon.

create table public.shared_contents (
  -- « asset-question-12 » pour un contenu livré avec l'application, sinon un UUID.
  key        text primary key check (char_length(key) between 1 and 60),
  kind       text not null
             check (kind in ('question', 'past_paper', 'knowledge', 'mock_exam')),
  payload    jsonb not null default '{}'::jsonb
             check (jsonb_typeof(payload) = 'object'
                    and octet_length(payload::text) <= 1200000),
  -- Une suppression reste visible, pour être appliquée sur chaque appareil.
  deleted    boolean not null default false,
  version    bigint not null unique,
  updated_at timestamptz not null default now()
);

create sequence private.shared_contents_version_seq;

-- Le verrou fait paraître les versions dans l'ordre : un appareil qui a lu
-- jusqu'à N ne peut pas manquer une version plus petite publiée après.
create function private.stamp_shared_content() returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  perform pg_advisory_xact_lock(727001);
  new.version := nextval('private.shared_contents_version_seq');
  new.updated_at := now();
  if new.deleted then
    new.payload := '{}'::jsonb;
  end if;
  return new;
end;
$$;

create trigger shared_contents_stamp
  before insert or update on public.shared_contents
  for each row execute function private.stamp_shared_content();

alter table public.shared_contents enable row level security;

revoke all on public.shared_contents from public, anon, authenticated;
grant select on public.shared_contents to anon, authenticated;
grant insert (key, kind, payload, deleted), update (key, kind, payload, deleted)
  on public.shared_contents to authenticated;

create policy shared_contents_select on public.shared_contents
  for select to anon, authenticated using (true);
create policy shared_contents_insert_admin on public.shared_contents
  for insert to authenticated with check ((select private.is_admin()));
create policy shared_contents_update_admin on public.shared_contents
  for update to authenticated
  using ((select private.is_admin())) with check ((select private.is_admin()));

revoke all on function private.stamp_shared_content() from public, anon, authenticated;
