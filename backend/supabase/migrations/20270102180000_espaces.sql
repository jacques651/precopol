-- PRECO-POL · espaces Gratuit et Premium, conditions des formateurs, paiement
-- du Premium validé à la main et questions à l'administrateur.
--
-- Rien ne devient Premium ici : l'administrateur choisit ensuite, contenu par
-- contenu. À installer après `20270102140000_mediatheque.sql`.

-- ------------------------------------- Cours, fiches et questions Premium

-- Les fiches de révision sont publiées comme les autres contenus.
alter table public.shared_contents drop constraint shared_contents_kind_check;
alter table public.shared_contents add constraint shared_contents_kind_check
  check (kind in ('question', 'past_paper', 'knowledge', 'mock_exam', 'program',
                  'flashcard'));

-- Même fonction qu'avant, avec trois types de plus. Le titre et la place d'un
-- contenu restent publics : le candidat voit ce que le Premium lui ouvrirait.
create or replace function private.stamp_shared_content() returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
  reserved text[] := case new.kind
    when 'past_paper' then array['correction']
    when 'mock_exam' then array['statement', 'correction']
    when 'knowledge' then array['content']
    when 'flashcard' then array['content']
    when 'question' then array['question_text', 'explanation', 'options']
    else array[]::text[] end;
begin
  perform pg_advisory_xact_lock(727001);
  new.version := nextval('private.shared_contents_version_seq');
  new.updated_at := now();
  if new.deleted then
    new.payload := '{}'::jsonb;
  end if;
  if coalesce(new.payload ->> 'is_premium', '0') <> '1' then
    delete from public.premium_contents where key = new.key;
  elsif new.payload ?| reserved then
    -- Un « upsert » passe deux fois ici : la seconde fois, la partie réservée
    -- est déjà retirée et ne doit pas être effacée.
    insert into public.premium_contents (key, payload)
    select new.key, coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb)
    from jsonb_each(new.payload) as e where e.key = any (reserved)
    on conflict (key) do update set payload = excluded.payload;
    new.payload := new.payload - reserved;
  end if;
  return new;
end;
$$;

-- -------------------------------------------- Médiathèque commune Premium

-- Le titre du fichier reste visible de tous ; son contenu, non.
alter table public.library_files
  add column is_premium boolean not null default false;

-- Possible dès la déclaration du fichier, ou avant d'accepter une proposition :
-- il n'est ainsi jamais lisible de tous, même un instant.
create function public.set_library_premium(file_id uuid, reserved boolean)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if not private.is_admin() then
    raise exception 'Réservé à l''administrateur.' using errcode = '42501';
  end if;
  update public.library_files f set is_premium = reserved
  from public.library_sections s
  where f.id = file_id and s.id = f.section_id and s.trainer_id is null;
  if not found then
    raise exception 'Ce fichier n''est plus dans la médiathèque commune.'
      using errcode = 'P0002';
  end if;
end;
$$;

-- Même règle qu'avant, avec l'abonnement en plus pour un fichier Premium.
drop policy mediatheque_files_select on storage.objects;
create policy mediatheque_files_select on storage.objects
  for select to authenticated
  using (bucket_id = 'mediatheque' and (exists (
    select 1 from public.library_files f
    where f.id = private.library_file_id(storage.objects.name)
      and storage.objects.name = f.id || '.' || f.extension
      and (not f.is_premium or (select private.has_premium())
           or private.manages_section(f.section_id)))
    or ((select private.is_admin()) and private.is_library_orphan(name))));

-- --------------------------- Conditions et moyens de paiement des formateurs

-- L'argent va directement au formateur : PRECO-POL n'encaisse et ne vérifie
-- rien. Ces lignes partent avec la fiche quand l'accès est retiré.
alter table public.trainer_cards
  add column conditions text not null default ''
    check (char_length(conditions) <= 1500),
  -- [{"name": "Orange Money", "number": "…", "holder": "…"}]
  add column payment_methods jsonb not null default '[]'::jsonb
    check (jsonb_typeof(payment_methods) = 'array');

-- Seuls les champs connus sont gardés.
create function private.clean_payment_methods(new_methods jsonb) returns jsonb
language plpgsql immutable set search_path = ''
as $$
declare
  methods jsonb := coalesce(new_methods, '[]'::jsonb);
begin
  if jsonb_typeof(methods) <> 'array' or jsonb_array_length(methods) > 6 then
    raise exception 'Indiquez 6 moyens de paiement au plus.' using errcode = 'P0001';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
      'name', btrim(coalesce(m.value ->> 'name', '')),
      'number', btrim(coalesce(m.value ->> 'number', '')),
      'holder', btrim(coalesce(m.value ->> 'holder', ''))) order by m.ordinality), '[]'::jsonb)
  into methods from jsonb_array_elements(methods) with ordinality as m;
  if exists (select 1 from jsonb_array_elements(methods) as m
      where char_length(m.value ->> 'name') not between 1 and 40
         or char_length(m.value ->> 'number') > 40
         or char_length(m.value ->> 'holder') > 80) then
    raise exception 'Vérifiez le nom et le numéro de chaque moyen de paiement.'
      using errcode = 'P0001';
  end if;
  return methods;
end;
$$;

create function public.save_my_trainer_terms(new_conditions text, new_methods jsonb)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if not private.is_trainer() then
    raise exception 'Réservé aux formateurs.' using errcode = '42501';
  end if;
  if char_length(btrim(coalesce(new_conditions, ''))) > 1500 then
    raise exception 'Vos conditions dépassent 1 500 caractères.' using errcode = 'P0001';
  end if;
  insert into public.trainer_cards (trainer_id, conditions, payment_methods)
  values (auth.uid(), btrim(coalesce(new_conditions, '')),
    private.clean_payment_methods(new_methods))
  on conflict (trainer_id) do update set
    conditions = excluded.conditions, payment_methods = excluded.payment_methods;
end;
$$;

-- Conditions d'un formateur, désigné par son compte ou par une de ses
-- formations. Tous lisent les conditions et le nom des moyens de paiement ; le
-- numéro et son titulaire n'arrivent qu'au candidat accepté (`follows_trainer`).
create function public.trainer_terms(
  target_trainer uuid default null, target_session uuid default null
) returns table (
  trainer_id uuid, name text, conditions text, payment_methods jsonb, numbers_shown boolean
)
language sql stable security definer set search_path = ''
as $$
  select p.id, coalesce(p.trainer_name, p.name), coalesce(c.conditions, ''),
    coalesce((
      select jsonb_agg(case when accepted.yes then m.value
        else jsonb_build_object('name', m.value -> 'name') end order by m.ordinality)
      from jsonb_array_elements(c.payment_methods) with ordinality as m), '[]'::jsonb),
    accepted.yes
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

-- ------------------------------------------- Payer le Premium sans prestataire

-- L'administrateur affiche ses numéros ; le candidat paie, note la référence
-- reçue, puis l'administrateur vérifie et valide la demande.
alter table public.payment_settings
  add column instructions text not null default ''
    check (char_length(instructions) <= 500),
  add column payment_methods jsonb not null default '[]'::jsonb
    check (jsonb_typeof(payment_methods) = 'array');
alter table public.premium_subscriptions
  add column payment_reference text not null default ''
    check (char_length(payment_reference) <= 80);

create function public.save_premium_payment_info(new_instructions text, new_methods jsonb)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if not private.is_admin() then
    raise exception 'Réservé à l''administrateur.' using errcode = '42501';
  end if;
  if char_length(btrim(coalesce(new_instructions, ''))) > 500 then
    raise exception 'Ces explications dépassent 500 caractères.' using errcode = 'P0001';
  end if;
  update public.payment_settings
  set instructions = btrim(coalesce(new_instructions, '')),
      payment_methods = private.clean_payment_methods(new_methods)
  where only_row;
end;
$$;

create function public.set_premium_reference(reference text) returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if char_length(btrim(coalesce(reference, ''))) not between 1 and 80 then
    raise exception 'Écrivez la référence en 80 caractères au plus.' using errcode = 'P0001';
  end if;
  update public.premium_subscriptions set payment_reference = btrim(reference)
  where user_id = auth.uid() and status = 'PENDING';
  if not found then
    raise exception 'Vous n''avez pas de demande Premium en attente.' using errcode = 'P0001';
  end if;
end;
$$;

-- ------------------------------------------- Questions à l'administrateur

create table public.admin_questions (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles (id) on delete cascade,
  user_name   text not null,
  title       text not null check (char_length(btrim(title)) between 1 and 120),
  question    text not null check (char_length(btrim(question)) between 1 and 1000),
  answer      text not null default '' check (char_length(answer) <= 3000),
  asked_at    timestamptz not null default now(),
  answered_at timestamptz,
  -- Faux quand une réponse n'a pas encore été lue.
  seen        boolean not null default true,
  check ((answer = '') = (answered_at is null))
);
create index admin_questions_user_idx on public.admin_questions (user_id, asked_at desc);
create index admin_questions_waiting_idx on public.admin_questions (asked_at)
  where answered_at is null;

create function public.ask_admin(question_title text, question_text text) returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  me public.profiles;
  new_id uuid;
begin
  -- Une question à la fois : la limite ne se contourne pas par envois simultanés.
  select * into me from public.profiles where id = auth.uid() for update;
  if not found then
    raise exception 'Connexion requise.' using errcode = '42501';
  end if;
  if not private.has_premium() then
    raise exception 'Les questions à l''administrateur sont réservées aux abonnés Premium.'
      using errcode = 'P0001';
  end if;
  if char_length(btrim(coalesce(question_title, ''))) not between 1 and 120 then
    raise exception 'Donnez un titre de 120 caractères au plus.' using errcode = 'P0001';
  end if;
  if char_length(btrim(coalesce(question_text, ''))) not between 1 and 1000 then
    raise exception 'Écrivez votre question en 1 000 caractères au plus.' using errcode = 'P0001';
  end if;
  if (select count(*) from public.admin_questions
      where user_id = me.id and answered_at is null) >= 5 then
    raise exception 'Vous avez déjà 5 questions sans réponse. Attendez une réponse avant d''en poser une autre.'
      using errcode = 'P0001';
  end if;
  insert into public.admin_questions (user_id, user_name, title, question)
  values (me.id, me.name, btrim(question_title), btrim(question_text)) returning id into new_id;
  return new_id;
end;
$$;

-- Répond, ou corrige une réponse déjà envoyée.
create function public.answer_admin_question(target_question uuid, answer_text text)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if not private.is_admin() then
    raise exception 'Réservé à l''administrateur.' using errcode = '42501';
  end if;
  if char_length(btrim(coalesce(answer_text, ''))) not between 1 and 3000 then
    raise exception 'Écrivez votre réponse en 3 000 caractères au plus.' using errcode = 'P0001';
  end if;
  update public.admin_questions
  set answer = btrim(answer_text), answered_at = now(), seen = false
  where id = target_question;
  if not found then
    raise exception 'Cette question n''existe plus.' using errcode = 'P0002';
  end if;
end;
$$;

create function public.see_admin_answers() returns void
language sql security definer set search_path = ''
as $$
  update public.admin_questions set seen = true
  where user_id = (select auth.uid()) and not seen;
$$;

-- Les réponses restent lisibles après la fin de l'abonnement.
alter table public.admin_questions enable row level security;
revoke all on public.admin_questions from public, anon, authenticated;
grant select, delete on public.admin_questions to authenticated;
create policy admin_questions_select on public.admin_questions
  for select to authenticated
  using (user_id = (select auth.uid()) or (select private.is_admin()));
create policy admin_questions_delete on public.admin_questions
  for delete to authenticated
  using ((user_id = (select auth.uid()) and answered_at is null)
         or (select private.is_admin()));

-- ------------------------------------ Formations ouvertes, avec leur formateur

-- Même liste qu'avant, avec le formateur en plus : sa fiche montre ses
-- formations. Une fonction ne change pas de colonnes : elle est recréée.
drop function public.open_training_sessions();
create function public.open_training_sessions() returns table (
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
    and s.concours_type = me.concours_type
    and (s.cycle is null or s.cycle = me.cycle)
    and not exists (
      select 1 from public.training_enrollments as e
      where e.session_id = s.id and e.candidate_id = me.id
        and e.status in ('PENDING', 'APPROVED'))
  order by s.created_at desc
  limit 200;
$$;
revoke all on function public.open_training_sessions() from public, anon;
grant execute on function public.open_training_sessions() to authenticated;

-- ------------------------------------------------------------------- Droits

revoke all on function private.clean_payment_methods(jsonb)
  from public, anon, authenticated;
revoke all on function
  public.set_library_premium(uuid, boolean),
  public.save_my_trainer_terms(text, jsonb),
  public.trainer_terms(uuid, uuid),
  public.save_premium_payment_info(text, jsonb),
  public.set_premium_reference(text),
  public.ask_admin(text, text),
  public.answer_admin_question(uuid, text),
  public.see_admin_answers()
  from public, anon;
grant execute on function
  public.set_library_premium(uuid, boolean),
  public.save_my_trainer_terms(text, jsonb),
  public.trainer_terms(uuid, uuid),
  public.save_premium_payment_info(text, jsonb),
  public.set_premium_reference(text),
  public.ask_admin(text, text),
  public.answer_admin_question(uuid, text),
  public.see_admin_answers()
  to authenticated;
-- Les conditions se lisent avant de créer un compte, comme la liste.
grant execute on function public.trainer_terms(uuid, uuid) to anon;
