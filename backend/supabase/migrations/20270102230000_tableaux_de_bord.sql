-- PRECO-POL · chiffres des tableaux de bord.
--
-- Lecture seule. Les semaines commencent le lundi, à l'heure du Burkina Faso
-- (UTC+0). À installer après `20270102220000_contenus_formateur.sql`.

-- Un abonnement ouvert par un essai du paiement en ligne n'a rien rapporté.
-- Validé par l'administrateur, il compte même si un essai a eu lieu avant.
create function private.is_test_subscription(target uuid) returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.premium_subscriptions s
    join public.premium_payments p on p.subscription_id = s.id
    where s.id = target and s.reviewed_by is null and p.test and p.status = 'PAID');
$$;

create function public.admin_dashboard() returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
declare
  week  timestamptz := date_trunc('week', now(), 'UTC');
  month timestamptz := date_trunc('month', now(), 'UTC');
  result jsonb;
begin
  if not private.is_admin() then
    raise exception 'Réservé à l''administrateur.' using errcode = '42501';
  end if;

  select jsonb_build_object(
    'candidates', count(*) filter (where role = 'CANDIDAT'),
    'candidates_week', count(*) filter (where role = 'CANDIDAT' and created_at >= week),
    'trainers', count(*) filter (where role = 'FORMATEUR'))
  into result from public.profiles;

  result := result || jsonb_build_object('trainers_month', (
    select count(distinct user_id) from public.trainer_applications
    where status = 'APPROVED' and reviewed_at >= month));

  -- La dernière échéance de chacun : un renouvellement prolonge la précédente.
  result := result || (
    select jsonb_build_object(
      'subscribers', count(*),
      'subscribers_ending', count(*) filter (where last_day <= now() + interval '7 days'))
    from (
      select max(expires_at) as last_day from public.premium_subscriptions
      where audience = 'CANDIDAT' and status = 'ACTIVE'
      group by user_id having max(expires_at) > now()) as current_ones);

  result := result || jsonb_build_object(
    'revenue_month', (
      select coalesce(sum(price), 0) from public.premium_subscriptions
      where status = 'ACTIVE' and reviewed_at >= month
        and not private.is_test_subscription(id)),
    'weeks', (
      select jsonb_agg(jsonb_build_object(
        'start', (w.start at time zone 'UTC')::date,
        'signups', (
          select count(*) from public.profiles
          where role <> 'ADMIN' and created_at >= w.start
            and created_at < w.start + interval '7 days'),
        'revenue', (
          select coalesce(sum(price), 0) from public.premium_subscriptions
          where status = 'ACTIVE' and reviewed_at >= w.start
            and reviewed_at < w.start + interval '7 days'
            and not private.is_test_subscription(id))) order by w.start)
      from (select week - n * interval '7 days' as start
            from generate_series(0, 7) as n) as w),
    'activity', (
      select coalesce(jsonb_agg(to_jsonb(e) order by e.at desc, e.kind desc), '[]'::jsonb)
      from (
        (select 'signup' as kind, name, '' as detail, created_at as at
         from public.profiles where role <> 'ADMIN'
         order by created_at desc limit 8)
        union all
        (select 'trainer_request', display_name, '', requested_at
         from public.trainer_applications order by requested_at desc limit 8)
        union all
        (select 'premium_request', user_name, plan_name, requested_at
         from public.premium_subscriptions order by requested_at desc limit 8)
        union all
        (select 'premium_validated', user_name, plan_name, reviewed_at
         from public.premium_subscriptions
         where status = 'ACTIVE' and not private.is_test_subscription(id)
         order by reviewed_at desc limit 8)
        union all
        (select 'question', user_name, title, asked_at
         from public.admin_questions order by asked_at desc limit 8)
        union all
        -- Médiathèque commune seulement : celle d'un formateur reste à lui.
        (select 'library_proposal', p.name, f.title, f.created_at
         from public.library_files f
         join public.library_sections s on s.id = f.section_id and s.trainer_id is null
         join public.profiles p on p.id = f.owner_id and p.role <> 'ADMIN'
         where f.ready order by f.created_at desc limit 8)
        -- Au même instant, la validation passe devant la demande.
        order by at desc, kind desc limit 8) as e));
  return result;
end;
$$;

-- ------------------------------------------------------------------- Droits

revoke all on function private.is_test_subscription(uuid) from public, anon, authenticated;
revoke all on function public.admin_dashboard() from public, anon;
grant execute on function public.admin_dashboard() to authenticated;
