-- PRECO-PN · catalogue des formations ouvertes et paiements visibles.

-- ---------------------------------------------------------------- Catalogue

-- Une session n'est annoncée que si son formateur le demande.
alter table public.training_sessions
  add column listed boolean not null default false,
  add column center text check (char_length(center) <= 120),
  add column starts_on date,
  add column ends_on date,
  add column next_meeting_at timestamptz,
  add constraint training_sessions_dates_check check (ends_on >= starts_on);

-- Le candidat ne lit pas les profils : le nom du centre est copié du profil,
-- puis le formateur peut le changer pour chaque session.
create function private.fill_session_center() returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  new.center := coalesce(new.center, (
    select left(coalesce(nullif(btrim(trainer_name), ''), name), 120)
    from public.profiles where id = new.trainer_id));
  return new;
end;
$$;
create trigger training_sessions_center
  before insert on public.training_sessions
  for each row execute function private.fill_session_center();
update public.training_sessions as s
  set center = left(coalesce(nullif(btrim(p.trainer_name), ''), p.name), 120)
  from public.profiles as p where p.id = s.trainer_id;

-- Remplace toutes les informations pratiques. Un champ vide efface la valeur.
create function public.set_training_session_details(target_session uuid, details jsonb)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  perform private.require_leader(target_session);
  if (details ->> 'ends_on')::date < (details ->> 'starts_on')::date then
    raise exception 'La date de fin vient avant la date de début.' using errcode = 'P0001';
  end if;
  update public.training_sessions
  set listed = coalesce((details ->> 'listed')::boolean, false),
      center = nullif(btrim(details ->> 'center'), ''),
      starts_on = (details ->> 'starts_on')::date,
      ends_on = (details ->> 'ends_on')::date,
      next_meeting_at = (details ->> 'next_meeting_at')::timestamptz
  where id = target_session;
end;
$$;

-- Sessions annoncées pour le concours de l'appelant. Le code n'en fait pas
-- partie : il reste réservé aux personnes à qui le formateur le donne.
create function public.open_training_sessions() returns table (
  id uuid, name text, concours_type text, cycle text,
  fee_amount numeric, center text, starts_on date, ends_on date
)
language sql stable security definer set search_path = ''
as $$
  select s.id, s.name, s.concours_type, s.cycle, s.fee_amount,
    s.center, s.starts_on, s.ends_on
  from public.training_sessions as s
  join public.profiles as t on t.id = s.trainer_id
  join public.profiles as me on me.id = auth.uid()
  where s.listed and s.status = 'OPEN' and t.role in ('FORMATEUR', 'ADMIN')
    and s.trainer_id <> me.id
    and s.concours_type = me.concours_type
    and (s.cycle is null or s.cycle = me.cycle)
    and not exists (
      select 1 from public.training_enrollments as e
      where e.session_id = s.id and e.candidate_id = me.id
        and e.status in ('PENDING', 'APPROVED'))
  order by s.created_at desc
  limit 200;
$$;

create function public.request_listed_training(target_session uuid) returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  session_code text;
begin
  select code into session_code from public.training_sessions
  where id = target_session and listed;
  if not found then
    raise exception 'Cette formation n''est plus proposée.' using errcode = 'P0002';
  end if;
  return public.request_training_enrollment(session_code);
end;
$$;

-- ---------------------------------------------------------------- Paiements

-- Suivi tenu par le formateur : aucun argent ne passe par l'application.
create table public.training_payments (
  id              uuid primary key,
  enrollment_id   uuid not null
                  references public.training_enrollments (id) on delete cascade,
  amount          numeric(12, 2) not null check (amount between 0 and 100000000),
  expected_amount numeric(12, 2) not null default 0
                  check (expected_amount between 0 and 100000000),
  status          text not null check (status in ('PAYE', 'PARTIEL', 'DU')),
  method          text check (char_length(method) <= 60),
  period          text check (char_length(period) <= 200),
  paid_at         timestamptz,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now()
);
create index training_payments_enrollment_idx
  on public.training_payments (enrollment_id);
create trigger training_payments_touch_updated_at
  before update on public.training_payments
  for each row execute function private.touch_updated_at();

create function private.sees_payment(target_enrollment uuid) returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.training_enrollments
    where id = target_enrollment
      and (candidate_id = (select auth.uid()) or private.leads_session(session_id))
  );
$$;

-- Ajoute ou remplace un paiement. Renvoyer le même ne le double pas.
create function public.save_training_payment(payment jsonb) returns void
language plpgsql security definer set search_path = ''
as $$
declare
  sent public.training_payments :=
    jsonb_populate_record(null::public.training_payments, payment);
  parent uuid;
begin
  select session_id into parent from public.training_enrollments
  where id = sent.enrollment_id;
  perform private.require_leader(parent);
  insert into public.training_payments as saved
    (id, enrollment_id, amount, expected_amount, status, method, period, paid_at, created_at)
  values (sent.id, sent.enrollment_id, sent.amount, coalesce(sent.expected_amount, 0),
    sent.status, sent.method, sent.period, sent.paid_at, coalesce(sent.created_at, now()))
  on conflict (id) do update
    set amount = excluded.amount, expected_amount = excluded.expected_amount,
        status = excluded.status, method = excluded.method,
        period = excluded.period, paid_at = excluded.paid_at
    -- Un paiement ne change pas d'inscription.
    where saved.enrollment_id = excluded.enrollment_id;
  if not found then
    raise exception 'Ce paiement appartient à une autre inscription.' using errcode = 'P0001';
  end if;
end;
$$;

-- Sans effet si le paiement n'existe déjà plus.
create function public.delete_training_payment(target_payment uuid) returns void
language plpgsql security definer set search_path = ''
as $$
declare
  parent uuid;
begin
  select e.session_id into parent
  from public.training_payments as p
  join public.training_enrollments as e on e.id = p.enrollment_id
  where p.id = target_payment;
  if not found then
    return;
  end if;
  perform private.require_leader(parent);
  delete from public.training_payments where id = target_payment;
end;
$$;

-- ------------------------------------------------------------------- Droits

alter table public.training_payments enable row level security;
revoke all on public.training_payments from public, anon, authenticated;
grant select on public.training_payments to authenticated;
create policy training_payments_select on public.training_payments
  for select to authenticated using (private.sees_payment(enrollment_id));

revoke all on function private.fill_session_center() from public, anon, authenticated;
revoke all on function private.sees_payment(uuid) from public, anon;
grant execute on function private.sees_payment(uuid) to authenticated;
revoke all on function
  public.set_training_session_details(uuid, jsonb),
  public.open_training_sessions(),
  public.request_listed_training(uuid),
  public.save_training_payment(jsonb),
  public.delete_training_payment(uuid)
  from public, anon;
grant execute on function
  public.set_training_session_details(uuid, jsonb),
  public.open_training_sessions(),
  public.request_listed_training(uuid),
  public.save_training_payment(jsonb),
  public.delete_training_payment(uuid)
  to authenticated;
