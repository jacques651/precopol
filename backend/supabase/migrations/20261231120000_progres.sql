-- PRECO-PN · étape 2 : progrès retrouvés d'un appareil à l'autre.
--
-- Chaque appareil garde son propre total par thème et le renvoie en entier.
-- Renvoyer deux fois le même total ne compte donc rien en double.

create table public.user_progress (
  user_id     uuid not null references public.profiles (id) on delete cascade,
  device_id   uuid not null,
  category_id integer not null,
  answered    integer not null check (answered >= 0),
  correct     integer not null check (correct between 0 and answered),
  updated_at  timestamptz not null default now(),
  primary key (user_id, device_id, category_id)
);

-- Aucun accès direct : la fonction ci-dessous ne touche que son appelant.
alter table public.user_progress enable row level security;
revoke all on public.user_progress from public, anon, authenticated;

-- Enregistre les totaux de cet appareil, puis renvoie ceux des autres,
-- additionnés par thème : [{category_id, answered, correct}, ...].
create function public.sync_my_progress(device uuid, totals jsonb) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := auth.uid();
begin
  if not exists (select 1 from public.profiles where id = me) then
    raise exception 'Connexion requise.' using errcode = '42501';
  end if;
  if jsonb_typeof(totals) <> 'array' or jsonb_array_length(totals) > 1000 then
    raise exception 'Progrès illisibles.' using errcode = 'P0001';
  end if;

  insert into public.user_progress as saved
    (user_id, device_id, category_id, answered, correct)
  select me, device, t.category_id, t.answered, t.correct
  from jsonb_to_recordset(totals)
    as t(category_id integer, answered integer, correct integer)
  on conflict (user_id, device_id, category_id) do update
    set answered = excluded.answered, correct = excluded.correct,
        updated_at = now()
    where (saved.answered, saved.correct)
      is distinct from (excluded.answered, excluded.correct);

  return coalesce((
    select jsonb_agg(jsonb_build_object('category_id', o.category_id,
      'answered', o.answered, 'correct', o.correct) order by o.category_id)
    from (
      select category_id, sum(answered) as answered, sum(correct) as correct
      from public.user_progress
      where user_id = me and device_id <> device
      group by category_id
    ) as o
  ), '[]'::jsonb);
end;
$$;

revoke all on function public.sync_my_progress(uuid, jsonb) from public, anon;
grant execute on function public.sync_my_progress(uuid, jsonb) to authenticated;
