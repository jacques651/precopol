-- PRECO-POL · formules par jour, semaine, mois ou année, pour les candidats
-- (Premium) et pour les formateurs (abonnement à leur espace), et tarifs que
-- chaque formateur demande à ses candidats.
--
-- Tant qu'aucune formule n'est proposée aux formateurs, leur espace est gratuit.

-- -------------------------------------------------------------- Formules

alter table public.premium_plans
  add column audience text not null default 'CANDIDAT'
    check (audience in ('CANDIDAT', 'FORMATEUR')),
  -- Une formule supprimée reste ici : des abonnements s'y rattachent.
  add column deleted boolean not null default false;
grant insert (audience), update (name, duration_days, price, benefits, deleted)
  on public.premium_plans to authenticated;

alter table public.premium_subscriptions
  add column audience text not null default 'CANDIDAT'
    check (audience in ('CANDIDAT', 'FORMATEUR'));
drop index public.premium_subscriptions_one_pending_idx;
create unique index premium_subscriptions_one_pending_idx
  on public.premium_subscriptions (user_id, audience) where status = 'PENDING';

-- L'abonnement d'un formateur n'ouvre pas les contenus Premium des candidats.
create or replace function private.has_premium() returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.premium_subscriptions
    where user_id = auth.uid() and audience = 'CANDIDAT'
      and status = 'ACTIVE' and expires_at > now()
  );
$$;

create or replace function public.request_premium(target_plan uuid) returns uuid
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
  select * into plan from public.premium_plans where id = target_plan and active and not deleted;
  if not found then
    raise exception 'Cette offre n''est plus proposée.' using errcode = 'P0002';
  end if;
  if plan.audience = 'FORMATEUR' and me.role <> 'FORMATEUR' then
    raise exception 'Réservé aux formateurs.' using errcode = '42501';
  end if;
  insert into public.premium_subscriptions
    (user_id, plan_id, user_name, plan_name, duration_days, price, audience)
  values (me.id, plan.id, coalesce(me.trainer_name, me.name), plan.name,
    plan.duration_days, plan.price, plan.audience)
  on conflict (user_id, audience) where status = 'PENDING' do nothing
  returning id into new_id;
  if new_id is null then
    raise exception 'Vous avez déjà une demande en attente.'
      using errcode = 'P0001';
  end if;
  return new_id;
end;
$$;

create or replace function private.activate_premium(target_request uuid, reviewer uuid)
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
  where user_id = target.user_id and audience = target.audience and status = 'ACTIVE';
  -- Payer pendant l'essai ne fait pas perdre les jours d'essai restants.
  if target.audience = 'FORMATEUR' then
    start_at := greatest(start_at, private.trainer_trial_end(target.user_id));
  end if;
  update public.premium_subscriptions
  set status = 'ACTIVE', reviewed_at = now(), reviewed_by = reviewer,
      starts_at = start_at,
      expires_at = start_at + make_interval(days => target.duration_days)
  where id = target_request;
end;
$$;

create or replace function public.start_premium_payment(target_plan uuid) returns jsonb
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
  where user_id = me.id and status = 'PENDING'
    and audience = (select audience from public.premium_plans where id = target_plan);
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

drop function public.set_premium_reference(text);
create function public.set_premium_reference(
  reference text, target_audience text default 'CANDIDAT'
) returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if char_length(btrim(coalesce(reference, ''))) not between 1 and 80 then
    raise exception 'Écrivez la référence en 80 caractères au plus.' using errcode = 'P0001';
  end if;
  update public.premium_subscriptions set payment_reference = btrim(reference)
  where user_id = auth.uid() and audience = target_audience and status = 'PENDING';
  if not found then
    raise exception 'Vous n''avez pas de demande en attente.' using errcode = 'P0001';
  end if;
end;
$$;

-- Pour choisir une autre formule, tant qu'aucun paiement n'est annoncé.
create function public.cancel_premium_request(target_audience text default 'CANDIDAT')
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  update public.premium_subscriptions set status = 'REFUSED', reviewed_at = now()
  where user_id = auth.uid() and audience = target_audience and status = 'PENDING'
    and payment_reference = '';
  if not found then
    raise exception 'Cette demande ne peut plus être annulée.' using errcode = 'P0001';
  end if;
end;
$$;

-- -------------------------------------------- Essai et blocage du formateur

alter table public.payment_settings
  add column trainer_trial_days integer not null default 14
    check (trainer_trial_days between 0 and 365),
  -- Jour où une formule est proposée aux formateurs alors qu'il n'y en avait
  -- aucune : ceux qui étaient déjà validés ont un essai complet dès ce jour.
  add column trainer_billing_since timestamptz;
grant update (trainer_trial_days) on public.payment_settings to authenticated;

create function private.start_trainer_billing() returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' and old.active and not old.deleted then
    return new;
  end if;
  if not exists (select 1 from public.premium_plans where audience = 'FORMATEUR'
      and active and not deleted and id <> new.id) then
    update public.payment_settings set trainer_billing_since = now() where only_row;
  end if;
  return new;
end;
$$;
create trigger premium_plans_start_trainer_billing
  after insert or update on public.premium_plans
  for each row when (new.audience = 'FORMATEUR' and new.active and not new.deleted)
  execute function private.start_trainer_billing();

create function private.trainer_trial_end(target uuid) returns timestamptz
language sql stable security definer set search_path = ''
as $$
  select greatest(s.trainer_billing_since, (
      select max(a.reviewed_at) from public.trainer_applications a
      where a.user_id = target and a.status = 'APPROVED'))
    + make_interval(days => s.trainer_trial_days)
  from public.payment_settings s;
$$;

create function private.trainer_paid_until(target uuid) returns timestamptz
language sql stable security definer set search_path = ''
as $$
  select max(expires_at) from public.premium_subscriptions
  where user_id = target and audience = 'FORMATEUR' and status = 'ACTIVE';
$$;

-- Vrai quand l'essai et l'abonnement sont finis. Jamais pour l'administrateur.
create function private.trainer_locked(target uuid) returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.profiles where id = target and role = 'FORMATEUR')
    and exists (select 1 from public.premium_plans
      where audience = 'FORMATEUR' and active and not deleted)
    and coalesce(private.trainer_trial_end(target) <= now(), false)
    and coalesce(private.trainer_paid_until(target) <= now(), true);
$$;

-- Ce que l'application montre au formateur connecté.
create function public.my_trainer_access() returns jsonb
language sql stable security definer set search_path = ''
as $$
  select jsonb_build_object(
    'locked', private.trainer_locked(p.id),
    'billed', exists (select 1 from public.premium_plans
      where audience = 'FORMATEUR' and active and not deleted),
    'trial_ends', private.trainer_trial_end(p.id),
    'paid_until', private.trainer_paid_until(p.id))
  from public.profiles p where p.id = auth.uid() and p.role = 'FORMATEUR';
$$;

-- Espace fermé : le formateur lit et supprime, mais ne crée ni ne publie plus.
create function private.require_trainer_access() returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  if private.trainer_locked(auth.uid()) then
    raise exception 'Votre essai ou votre abonnement est terminé. Choisissez une formule pour continuer.'
      using errcode = 'P0001';
  end if;
  return new;
end;
$$;

create trigger training_sessions_access before insert or update on public.training_sessions
  for each row execute function private.require_trainer_access();
create trigger training_documents_access before insert or update on public.training_documents
  for each row execute function private.require_trainer_access();
create trigger training_payments_access before insert or update on public.training_payments
  for each row execute function private.require_trainer_access();
create trigger announcements_access before insert or update on public.announcements
  for each row execute function private.require_trainer_access();
create trigger trainer_cards_access before insert or update on public.trainer_cards
  for each row execute function private.require_trainer_access();
create trigger library_sections_access before insert or update on public.library_sections
  for each row execute function private.require_trainer_access();
create trigger library_folders_access before insert or update on public.library_folders
  for each row execute function private.require_trainer_access();
create trigger library_files_access before insert or update on public.library_files
  for each row execute function private.require_trainer_access();
create trigger forum_posts_access before insert on public.forum_posts
  for each row when (new.session_id is not null)
  execute function private.require_trainer_access();
-- Refuser une demande ou retirer un membre reste possible.
create trigger training_enrollments_access before update on public.training_enrollments
  for each row when ((new.status = 'APPROVED' and old.status <> 'APPROVED')
    or (new.access = 'ACTIVE' and old.access <> 'ACTIVE'))
  execute function private.require_trainer_access();
create trigger trainer_links_access before update on public.trainer_links
  for each row when (new.status = 'ACCEPTED' and old.status <> 'ACCEPTED')
  execute function private.require_trainer_access();

-- Nouvelle demande d'un candidat, ou demande renvoyée après un refus.
create function private.require_open_trainer() returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
  trainer uuid := case when tg_table_name = 'trainer_links'
    then (to_jsonb(new) ->> 'trainer_id')::uuid
    else (select trainer_id from public.training_sessions
          where id = (to_jsonb(new) ->> 'session_id')::uuid) end;
begin
  if private.trainer_locked(trainer) then
    raise exception 'Ce formateur ne reçoit pas de nouvelles demandes pour le moment.'
      using errcode = 'P0001';
  end if;
  return new;
end;
$$;
create trigger trainer_links_open before insert on public.trainer_links
  for each row execute function private.require_open_trainer();
create trigger trainer_links_reopen before update on public.trainer_links
  for each row when (new.status = 'PENDING' and old.status <> 'PENDING')
  execute function private.require_open_trainer();
create trigger training_enrollments_open before insert on public.training_enrollments
  for each row execute function private.require_open_trainer();
create trigger training_enrollments_reopen before update on public.training_enrollments
  for each row when (new.status = 'PENDING' and old.status <> 'PENDING')
  execute function private.require_open_trainer();

-- Ses formations ne sont plus annoncées tant que son espace est fermé.
create or replace function public.open_training_sessions() returns table (
  id uuid, name text, concours_type text, cycle text,
  fee_amount numeric, center text, starts_on date, ends_on date, trainer_id uuid
)
language sql stable security definer set search_path = ''
as $$
  select s.id, s.name, s.concours_type, s.cycle, s.fee_amount,
    s.center, s.starts_on, s.ends_on, s.trainer_id
  from public.training_sessions as s
  join public.profiles as t on t.id = s.trainer_id
  join public.profiles as me on me.id = auth.uid()
  where s.listed and s.status = 'OPEN' and t.role in ('FORMATEUR', 'ADMIN')
    and s.trainer_id <> me.id
    and not private.trainer_locked(s.trainer_id)
    and s.concours_type = me.concours_type
    and (s.cycle is null or s.cycle = me.cycle)
    and not exists (
      select 1 from public.training_enrollments as e
      where e.session_id = s.id and e.candidate_id = me.id
        and e.status in ('PENDING', 'APPROVED'))
  order by s.created_at desc
  limit 200;
$$;

-- ------------------------------------------------- Tarifs d'un formateur

-- [{"name": "Mensuel", "days": 30, "price": 5000, "details": "…"}]
alter table public.trainer_cards
  add column prices jsonb not null default '[]'::jsonb
    check (jsonb_typeof(prices) = 'array');

create function public.save_my_trainer_prices(new_prices jsonb) returns void
language plpgsql security definer set search_path = ''
as $$
declare
  cleaned jsonb;
begin
  if not private.is_trainer() then
    raise exception 'Réservé aux formateurs.' using errcode = '42501';
  end if;
  if jsonb_typeof(new_prices) is distinct from 'array' or jsonb_array_length(new_prices) > 12 then
    raise exception 'Indiquez 12 tarifs au plus.' using errcode = 'P0001';
  end if;
  if exists (select 1 from jsonb_array_elements(new_prices) as m
      where char_length(btrim(coalesce(m.value ->> 'name', ''))) not between 1 and 80
         or char_length(btrim(coalesce(m.value ->> 'details', ''))) > 300
         or case when jsonb_typeof(m.value -> 'days') = 'number'
              then (m.value ->> 'days')::numeric not between 1 and 3650
                or (m.value ->> 'days')::numeric % 1 <> 0 else true end
         or case when jsonb_typeof(m.value -> 'price') = 'number'
              then (m.value ->> 'price')::numeric not between 0 and 100000000
                or (m.value ->> 'price')::numeric % 1 <> 0 else true end) then
    raise exception 'Vérifiez le nom, la durée et le prix de chaque tarif.'
      using errcode = 'P0001';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
      'name', btrim(m.value ->> 'name'), 'days', (m.value ->> 'days')::numeric::integer,
      'price', (m.value ->> 'price')::numeric::bigint,
      'details', btrim(coalesce(m.value ->> 'details', ''))) order by m.ordinality), '[]'::jsonb)
  into cleaned from jsonb_array_elements(new_prices) with ordinality as m;
  insert into public.trainer_cards (trainer_id, prices) values (auth.uid(), cleaned)
  on conflict (trainer_id) do update set prices = excluded.prices;
end;
$$;

-- Comme avant, avec les tarifs, et si ce formateur reçoit des demandes.
drop function public.trainer_terms(uuid, uuid);
create function public.trainer_terms(
  target_trainer uuid default null, target_session uuid default null
) returns table (
  trainer_id uuid, name text, conditions text, payment_methods jsonb, numbers_shown boolean,
  prices jsonb, accepting boolean
)
language sql stable security definer set search_path = ''
as $$
  select p.id, coalesce(p.trainer_name, p.name), coalesce(c.conditions, ''),
    coalesce((
      select jsonb_agg(case when accepted.yes then m.value
        else jsonb_build_object('name', m.value -> 'name') end order by m.ordinality)
      from jsonb_array_elements(c.payment_methods) with ordinality as m), '[]'::jsonb),
    accepted.yes, coalesce(c.prices, '[]'::jsonb), not private.trainer_locked(p.id)
  from public.profiles p
  left join public.trainer_cards c on c.trainer_id = p.id
  cross join lateral (select coalesce(p.id = (select auth.uid()), false)
    or private.follows_trainer(p.id) as yes) as accepted
  where p.role in ('FORMATEUR', 'ADMIN')
    and case when target_session is null then p.id = target_trainer and (
      p.id = (select auth.uid()) or c.listed
      or exists (select 1 from public.trainer_links l
        where l.trainer_id = p.id and l.candidate_id = (select auth.uid())))
    else exists (select 1 from public.training_sessions s
      where s.id = target_session and s.trainer_id = p.id and (
        s.trainer_id = (select auth.uid())
        or (s.listed and s.status = 'OPEN')
        or exists (select 1 from public.training_enrollments e
          where e.session_id = s.id and e.candidate_id = (select auth.uid()))))
    end;
$$;

-- ------------------------------------------------------------------- Droits

revoke all on function private.start_trainer_billing(), private.trainer_trial_end(uuid),
  private.trainer_paid_until(uuid), private.trainer_locked(uuid),
  private.require_trainer_access(), private.require_open_trainer(),
  public.set_premium_reference(text, text), public.cancel_premium_request(text),
  public.my_trainer_access(),
  public.save_my_trainer_prices(jsonb), public.trainer_terms(uuid, uuid)
  from public, anon, authenticated;
grant execute on function public.set_premium_reference(text, text),
  public.cancel_premium_request(text),
  public.my_trainer_access(), public.save_my_trainer_prices(jsonb),
  public.trainer_terms(uuid, uuid) to authenticated;
grant execute on function public.trainer_terms(uuid, uuid) to anon;
