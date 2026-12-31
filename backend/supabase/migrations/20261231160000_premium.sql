-- PRECO-PN · étape 4 : offres, demandes et abonnements Premium.
--
-- Aucun paiement ici : l'administrateur valide après avoir été payé autrement.

create table public.premium_plans (
  id            uuid primary key default gen_random_uuid(),
  name          text not null check (char_length(btrim(name)) between 1 and 80),
  duration_days integer not null check (duration_days between 1 and 3650),
  price         numeric(12, 2) not null default 0
                check (price between 0 and 100000000),
  benefits      text check (char_length(benefits) <= 500),
  active        boolean not null default true,
  created_at    timestamptz not null default now()
);

create table public.premium_subscriptions (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null references public.profiles (id) on delete cascade,
  plan_id       uuid not null references public.premium_plans (id),
  -- Copies faites à la demande : changer l'offre ne change pas ce qui a été
  -- demandé.
  user_name     text not null,
  plan_name     text not null,
  duration_days integer not null,
  price         numeric(12, 2) not null,
  status        text not null default 'PENDING'
                check (status in ('PENDING', 'ACTIVE', 'REFUSED')),
  requested_at  timestamptz not null default now(),
  reviewed_at   timestamptz,
  reviewed_by   uuid references public.profiles (id) on delete set null,
  starts_at     timestamptz,
  expires_at    timestamptz,
  check ((status = 'ACTIVE') = (expires_at is not null))
);
create unique index premium_subscriptions_one_pending_idx
  on public.premium_subscriptions (user_id) where status = 'PENDING';
create index premium_subscriptions_user_idx
  on public.premium_subscriptions (user_id, expires_at desc);

-- ----------------------------------------- Fonctions appelées par l'appli

create function public.request_premium(target_plan uuid) returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  me public.profiles;
  plan public.premium_plans;
  new_id uuid;
begin
  select * into me from public.profiles where id = auth.uid();
  if not found then
    raise exception 'Connexion requise.' using errcode = '42501';
  end if;
  select * into plan from public.premium_plans where id = target_plan and active;
  if not found then
    raise exception 'Cette offre n''est plus proposée.' using errcode = 'P0002';
  end if;
  insert into public.premium_subscriptions
    (user_id, plan_id, user_name, plan_name, duration_days, price)
  values (me.id, plan.id, me.name, plan.name, plan.duration_days, plan.price)
  on conflict (user_id) where status = 'PENDING' do nothing
  returning id into new_id;
  if new_id is null then
    raise exception 'Vous avez déjà une demande Premium en attente.'
      using errcode = 'P0001';
  end if;
  return new_id;
end;
$$;

create function public.review_premium_request(target_request uuid, approved boolean)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  target public.premium_subscriptions;
  start_at timestamptz;
begin
  if not private.is_admin() then
    raise exception 'Réservé à l''administrateur.' using errcode = '42501';
  end if;
  select * into target from public.premium_subscriptions
  where id = target_request for update;
  if not found or target.status <> 'PENDING' then
    raise exception 'Cette demande a déjà été traitée.' using errcode = 'P0001';
  end if;
  if approved then
    -- Un renouvellement s'ajoute à la période en cours, sans la raccourcir.
    select greatest(now(), max(expires_at)) into start_at
    from public.premium_subscriptions
    where user_id = target.user_id and status = 'ACTIVE';
  end if;
  update public.premium_subscriptions
  set status = case when approved then 'ACTIVE' else 'REFUSED' end,
      reviewed_at = now(), reviewed_by = auth.uid(),
      starts_at = start_at,
      expires_at = start_at + make_interval(days => target.duration_days)
  where id = target_request;
end;
$$;

-- ------------------------------------------------------------------- Droits

alter table public.premium_plans enable row level security;
alter table public.premium_subscriptions enable row level security;
revoke all on public.premium_plans, public.premium_subscriptions
  from public, anon, authenticated;
grant select on public.premium_plans to anon, authenticated;
grant insert (name, duration_days, price, benefits), update (active)
  on public.premium_plans to authenticated;
grant select on public.premium_subscriptions to authenticated;

create policy premium_plans_select on public.premium_plans
  for select to anon, authenticated using (true);
create policy premium_plans_insert_admin on public.premium_plans
  for insert to authenticated with check ((select private.is_admin()));
create policy premium_plans_update_admin on public.premium_plans
  for update to authenticated
  using ((select private.is_admin())) with check ((select private.is_admin()));
create policy premium_subscriptions_select on public.premium_subscriptions
  for select to authenticated
  using (user_id = (select auth.uid()) or (select private.is_admin()));

revoke all on function public.request_premium(uuid),
  public.review_premium_request(uuid, boolean) from public, anon;
grant execute on function public.request_premium(uuid),
  public.review_premium_request(uuid, boolean) to authenticated;
