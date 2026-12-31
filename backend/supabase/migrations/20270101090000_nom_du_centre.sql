-- PRECO-PN · le formateur corrige lui-même le nom de son centre.
--
-- Les sessions existantes et les messages du forum gardent l'ancien nom.

create function public.set_my_center_name(center_name text) returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if not private.is_trainer() then
    raise exception 'Réservé aux formateurs.' using errcode = '42501';
  end if;
  if char_length(btrim(coalesce(center_name, ''))) not between 1 and 120 then
    raise exception 'Écrivez un nom de 120 caractères au plus.' using errcode = 'P0001';
  end if;
  update public.profiles set trainer_name = btrim(center_name) where id = auth.uid();
end;
$$;
revoke all on function public.set_my_center_name(text) from public, anon;
grant execute on function public.set_my_center_name(text) to authenticated;
