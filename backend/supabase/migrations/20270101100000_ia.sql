-- PRECO-PN · limites de l'assistant IA.
--
-- La clé du fournisseur n'est pas ici : elle est dans les secrets de la
-- fonction « assistant », qui appelle take_ai_request avant chaque question.

create table public.ai_settings (
  only_row        boolean primary key default true check (only_row),
  -- Fermé tant que l'administrateur n'a pas de fournisseur.
  enabled         boolean not null default false,
  candidate_limit integer not null default 10 check (candidate_limit between 0 and 1000),
  staff_limit     integer not null default 50 check (staff_limit between 0 and 1000),
  daily_total     integer not null default 300 check (daily_total between 0 and 100000)
);
insert into public.ai_settings default values;

create table public.ai_usage (
  user_id  uuid not null references public.profiles (id) on delete cascade,
  day      date not null,
  requests integer not null default 0,
  primary key (user_id, day)
);
create index ai_usage_day_idx on public.ai_usage (day);

-- Jour UTC, le même qu'au Burkina Faso.
create function private.ai_state(rules public.ai_settings) returns jsonb
language sql stable security definer set search_path = ''
as $$
  select jsonb_build_object(
    'enabled', rules.enabled,
    'used', coalesce((select requests from public.ai_usage
      where user_id = auth.uid() and day = (now() at time zone 'utc')::date), 0),
    'limit', case when private.is_trainer() then rules.staff_limit
                  else rules.candidate_limit end,
    'full', rules.daily_total <= coalesce((select sum(requests) from public.ai_usage
      where day = (now() at time zone 'utc')::date), 0));
$$;

create function public.my_ai_allowance() returns jsonb
language sql stable security definer set search_path = ''
as $$
  select private.ai_state(s) from public.ai_settings as s;
$$;

-- Compte une question, ou la refuse. Une question sans réponse reste comptée :
-- sinon, des échecs répétés permettraient de dépasser la limite.
create function public.take_ai_request() returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  rules public.ai_settings;
  state jsonb;
begin
  if not exists (select 1 from public.profiles where id = auth.uid()) then
    raise exception 'Connexion requise.' using errcode = '42501';
  end if;
  -- Une demande à la fois : deux envois simultanés ne passent pas la limite.
  select * into rules from public.ai_settings for update;
  state := private.ai_state(rules);
  if not rules.enabled then
    raise exception 'L''assistant en ligne n''est pas ouvert.' using errcode = 'P0001';
  end if;
  if (state ->> 'used')::integer >= (state ->> 'limit')::integer then
    raise exception 'Vous avez posé toutes vos questions du jour. Revenez demain.'
      using errcode = 'P0001';
  end if;
  if (state ->> 'full')::boolean then
    raise exception 'L''assistant a atteint sa limite du jour. Revenez demain.'
      using errcode = 'P0001';
  end if;
  insert into public.ai_usage as mine (user_id, day, requests)
  values (auth.uid(), (now() at time zone 'utc')::date, 1)
  on conflict (user_id, day) do update set requests = mine.requests + 1;
  return state;
end;
$$;

alter table public.ai_settings enable row level security;
alter table public.ai_usage enable row level security;
revoke all on public.ai_settings, public.ai_usage from public, anon, authenticated;
grant select, update (enabled, candidate_limit, staff_limit, daily_total)
  on public.ai_settings to authenticated;
grant select on public.ai_usage to authenticated;
create policy ai_settings_admin_select on public.ai_settings
  for select to authenticated using ((select private.is_admin()));
create policy ai_settings_admin_update on public.ai_settings
  for update to authenticated
  using ((select private.is_admin())) with check ((select private.is_admin()));
create policy ai_usage_select on public.ai_usage
  for select to authenticated
  using (user_id = (select auth.uid()) or (select private.is_admin()));

revoke all on function private.ai_state(public.ai_settings) from public, anon, authenticated;
revoke all on function public.my_ai_allowance(), public.take_ai_request() from public, anon;
grant execute on function public.my_ai_allowance(), public.take_ai_request() to authenticated;
