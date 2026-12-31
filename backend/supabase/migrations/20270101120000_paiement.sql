-- PRECO-PN · étape 6 : paiement mobile du Premium, en mode test.
--
-- L'application ne fixe jamais le montant et n'annonce jamais un paiement reçu.
-- La fonction « paiement » relit l'état chez le prestataire, puis appelle
-- settle_premium_payment avec la clé du serveur.

create table public.payment_settings (
  only_row boolean primary key default true check (only_row),
  enabled  boolean not null default false
);
insert into public.payment_settings default values;

create table public.premium_payments (
  id              uuid primary key default gen_random_uuid(),
  subscription_id uuid not null
                  references public.premium_subscriptions (id) on delete cascade,
  user_id         uuid not null references public.profiles (id) on delete cascade,
  user_name       text not null,
  plan_name       text not null,
  amount          integer not null check (amount > 0),
  status          text not null default 'PENDING'
                  check (status in ('PENDING', 'PAID', 'FAILED')),
  -- Paiement d'essai, sans argent réel. Seul ce mode existe pour l'instant.
  test            boolean not null default true,
  token           text unique,
  page_url        text,
  created_at      timestamptz not null default now(),
  settled_at      timestamptz,
  check ((token is null) = (page_url is null))
);
create index premium_payments_user_idx
  on public.premium_payments (user_id, created_at desc);
create index premium_payments_subscription_idx
  on public.premium_payments (subscription_id);

-- ------------------------------------------------------------- Activation

-- Partagée par la validation de l'administrateur et par le paiement.
create function private.activate_premium(target_request uuid, reviewer uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  target public.premium_subscriptions;
  start_at timestamptz;
begin
  select * into target from public.premium_subscriptions where id = target_request;
  -- Deux activations simultanées s'ajoutent au lieu de se recouvrir.
  perform 1 from public.profiles where id = target.user_id for update;
  select greatest(now(), max(expires_at)) into start_at
  from public.premium_subscriptions
  where user_id = target.user_id and status = 'ACTIVE';
  update public.premium_subscriptions
  set status = 'ACTIVE', reviewed_at = now(), reviewed_by = reviewer,
      starts_at = start_at,
      expires_at = start_at + make_interval(days => target.duration_days)
  where id = target_request;
end;
$$;

create or replace function public.review_premium_request(target_request uuid, approved boolean)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  owner uuid;
  current_status text;
begin
  if not private.is_admin() then
    raise exception 'Réservé à l''administrateur.' using errcode = '42501';
  end if;
  -- Même ordre de verrouillage que le paiement : le compte, puis la demande.
  select user_id into owner from public.premium_subscriptions where id = target_request;
  perform 1 from public.profiles where id = owner for update;
  select status into current_status from public.premium_subscriptions
  where id = target_request for update;
  if current_status is distinct from 'PENDING' then
    raise exception 'Cette demande a déjà été traitée.' using errcode = 'P0001';
  end if;
  if approved then
    perform private.activate_premium(target_request, auth.uid());
  else
    update public.premium_subscriptions
    set status = 'REFUSED', reviewed_at = now(), reviewed_by = auth.uid()
    where id = target_request;
  end if;
end;
$$;

-- ------------------------------------------------- Appelées par le candidat

-- Prépare un paiement, ou reprend celui qui est ouvert pour la même offre.
create function public.start_premium_payment(target_plan uuid) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  me public.profiles;
  request public.premium_subscriptions;
  payment public.premium_payments;
  new_request uuid;
begin
  select * into me from public.profiles where id = auth.uid() for update;
  if not found then
    raise exception 'Connexion requise.' using errcode = '42501';
  end if;
  if not (select enabled from public.payment_settings) then
    raise exception 'Le paiement en ligne n''est pas ouvert.' using errcode = 'P0001';
  end if;
  select * into request from public.premium_subscriptions
  where user_id = me.id and status = 'PENDING';
  if request.plan_id is distinct from target_plan then
    -- Le candidat a changé d'avis. S'il paie quand même l'ancienne page,
    -- settle_premium_payment lui donne l'offre payée.
    update public.premium_subscriptions
    set status = 'REFUSED', reviewed_at = now() where id = request.id;
    new_request := public.request_premium(target_plan);
    select * into request from public.premium_subscriptions where id = new_request;
  end if;
  if request.price < 1 or request.price <> trunc(request.price) then
    raise exception 'Cette offre ne se paie pas en ligne. Faites une demande.'
      using errcode = 'P0001';
  end if;

  -- Une page de paiement se ferme au bout de 24 heures.
  select * into payment from public.premium_payments
  where subscription_id = request.id and status = 'PENDING'
    and created_at > now() - interval '20 hours'
  order by created_at desc limit 1;
  if not found then
    if (select count(*) from public.premium_payments
        where user_id = me.id and created_at > now() - interval '1 day') >= 10 then
      raise exception 'Trop d''essais de paiement. Réessayez demain.'
        using errcode = 'P0001';
    end if;
    insert into public.premium_payments
      (subscription_id, user_id, user_name, plan_name, amount)
    values (request.id, me.id, me.name, request.plan_name, request.price)
    returning * into payment;
  end if;
  return jsonb_build_object('id', payment.id, 'amount', payment.amount,
    'plan', payment.plan_name, 'token', payment.token, 'url', payment.page_url);
end;
$$;

-- Paiements du compte dont l'issue reste à relire chez le prestataire.
create function public.my_open_payment_tokens() returns jsonb
language sql stable security definer set search_path = ''
as $$
  select coalesce(jsonb_agg(token), '[]'::jsonb) from (
    select token from public.premium_payments
    where user_id = auth.uid() and status = 'PENDING' and token is not null
      and created_at > now() - interval '7 days'
    order by created_at desc limit 5) as recent;
$$;

-- ------------------------------------------------- Appelées par le serveur

-- Garde la première page créée, et la renvoie : deux appuis ne donnent pas
-- deux factures à payer.
create function public.attach_premium_payment(target_payment uuid, new_token text, new_url text)
returns text
language sql security definer set search_path = ''
as $$
  update public.premium_payments
  set token = coalesce(token, new_token), page_url = coalesce(page_url, new_url)
  where id = target_payment
  returning page_url;
$$;

create function public.premium_payment_is_open(pay_token text) returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.premium_payments
    where token = pay_token and status <> 'PAID');
$$;

-- Enregistre l'issue lue chez le prestataire. Sans effet la seconde fois.
create function public.settle_premium_payment(pay_token text, paid boolean, paid_amount numeric)
returns text
language plpgsql security definer set search_path = ''
as $$
declare
  payment public.premium_payments;
begin
  select * into payment from public.premium_payments where token = pay_token;
  if not found then
    raise exception 'Paiement inconnu.' using errcode = 'P0002';
  end if;
  perform 1 from public.profiles where id = payment.user_id for update;
  select * into payment from public.premium_payments where id = payment.id for update;
  if payment.status = 'PAID' then
    return 'PAID';
  end if;
  if not paid then
    update public.premium_payments
    set status = 'FAILED', settled_at = now() where id = payment.id;
    return 'FAILED';
  end if;
  if paid_amount is distinct from payment.amount then
    raise exception 'Montant inattendu.' using errcode = 'P0001';
  end if;
  update public.premium_payments
  set status = 'PAID', settled_at = now() where id = payment.id;
  -- L'administrateur a pu activer la demande à la main entre-temps.
  if (select status from public.premium_subscriptions
      where id = payment.subscription_id) <> 'ACTIVE' then
    perform private.activate_premium(payment.subscription_id, null);
  end if;
  return 'PAID';
end;
$$;

-- ------------------------------------------------------------------- Droits

alter table public.payment_settings enable row level security;
alter table public.premium_payments enable row level security;
revoke all on public.payment_settings, public.premium_payments
  from public, anon, authenticated;
grant select, update (enabled) on public.payment_settings to authenticated;
grant select on public.premium_payments to authenticated;
create policy payment_settings_select on public.payment_settings
  for select to authenticated using (true);
create policy payment_settings_update_admin on public.payment_settings
  for update to authenticated
  using ((select private.is_admin())) with check ((select private.is_admin()));
create policy premium_payments_select on public.premium_payments
  for select to authenticated
  using (user_id = (select auth.uid()) or (select private.is_admin()));

revoke all on function private.activate_premium(uuid, uuid)
  from public, anon, authenticated;
revoke all on function public.start_premium_payment(uuid),
  public.my_open_payment_tokens() from public, anon;
grant execute on function public.start_premium_payment(uuid),
  public.my_open_payment_tokens() to authenticated;
revoke all on function public.attach_premium_payment(uuid, text, text),
  public.premium_payment_is_open(text),
  public.settle_premium_payment(text, boolean, numeric)
  from public, anon, authenticated;
grant execute on function public.attach_premium_payment(uuid, text, text),
  public.premium_payment_is_open(text),
  public.settle_premium_payment(text, boolean, numeric) to service_role;
