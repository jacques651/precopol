-- PRECO-PN · carnet de révision retrouvé d'un appareil à l'autre.
--
-- Un seul carnet par compte. L'appareil réunit lui-même ses changements et
-- ceux des autres, puis envoie le résultat avec le numéro de version qu'il a
-- lu : si un autre appareil a écrit entre-temps, l'envoi est refusé.

create table public.study_logs (
  user_id    uuid primary key references public.profiles (id) on delete cascade,
  version    bigint not null default 1,
  log        jsonb not null
             check (jsonb_typeof(log) = 'object'
                    and octet_length(log::text) <= 400000),
  updated_at timestamptz not null default now()
);

alter table public.study_logs enable row level security;
revoke all on public.study_logs from public, anon, authenticated;
grant select on public.study_logs to authenticated;
create policy study_logs_select on public.study_logs
  for select to authenticated using (user_id = (select auth.uid()));

-- `seen` vaut 0 pour un premier envoi. Renvoie la nouvelle version, ou 0 si le
-- carnet a changé depuis la lecture.
create function public.save_my_study_log(seen bigint, new_log jsonb) returns bigint
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := auth.uid();
  saved bigint;
begin
  if not exists (select 1 from public.profiles where id = me) then
    raise exception 'Connexion requise.' using errcode = '42501';
  end if;
  if seen = 0 then
    insert into public.study_logs (user_id, log) values (me, new_log)
    on conflict (user_id) do nothing
    returning version into saved;
  else
    update public.study_logs
    set log = new_log, version = version + 1, updated_at = now()
    where user_id = me and version = seen
    returning version into saved;
  end if;
  return coalesce(saved, 0);
end;
$$;

revoke all on function public.save_my_study_log(bigint, jsonb) from public, anon;
grant execute on function public.save_my_study_log(bigint, jsonb) to authenticated;
