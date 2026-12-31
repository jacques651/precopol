-- Vérifie un vrai projet Supabase après les migrations.
--
-- Joue le parcours d'un formateur, d'un candidat et d'un administrateur fictifs,
-- puis finit TOUJOURS par une erreur, pour que rien ne soit enregistré.
-- Réussi si le message est « VERIFICATION REUSSIE, rien n'est enregistré ».
do $$
declare
  trainer uuid := gen_random_uuid();
  candidate uuid := gen_random_uuid();
  other uuid := gen_random_uuid();
  boss uuid := gen_random_uuid();
  session uuid;
  code text;
  item uuid;
  plan uuid;
  bad text;
begin
  -- Aucune table sans règles d'accès.
  select string_agg(relname, ', ') into bad from pg_class
  where relnamespace = 'public'::regnamespace and relkind = 'r' and not relrowsecurity;
  if bad is not null then raise exception 'Tables sans protection : %', bad; end if;

  -- Un visiteur n'exécute qu'une seule fonction interne.
  select string_agg(p.proname, ', ') into bad from pg_proc p
  where p.pronamespace = 'private'::regnamespace and p.proname <> 'is_staff'
    and has_function_privilege('anon', p.oid, 'execute');
  if bad is not null then raise exception 'Fonctions internes ouvertes : %', bad; end if;

  insert into auth.users (id, email, raw_user_meta_data) values
    (trainer, trainer || '@verification.invalid', '{"name":"Formateur","cycle":"OFFICIER","concours_type":"PRO"}'),
    (candidate, candidate || '@verification.invalid', '{"name":"Candidat","cycle":"OFFICIER","concours_type":"PRO","role":"ADMIN"}'),
    (other, other || '@verification.invalid', '{"name":"Autre","cycle":"OFFICIER","concours_type":"PRO"}'),
    (boss, boss || '@verification.invalid', '{"name":"Admin"}');
  if (select role from public.profiles where id = candidate) is distinct from 'CANDIDAT' then
    raise exception 'Comptes : le rôle demandé à l''inscription a été accepté';
  end if;
  update public.profiles set role = 'ADMIN' where id = boss;
  update public.profiles set role = 'FORMATEUR', trainer_name = 'Centre' where id = trainer;

  -- Contenus : publiés par l'administrateur, lus sans compte.
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claim.sub', candidate::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', candidate, 'role', 'authenticated')::text, true);
  if auth.uid() is distinct from candidate then raise exception 'Identité simulée non reconnue'; end if;
  begin
    insert into public.shared_contents (key, kind, payload) values ('verification', 'question', '{}');
    raise exception 'ECHEC : un candidat a publié un contenu';
  exception when insufficient_privilege then null;
  end;
  begin
    update public.profiles set role = 'ADMIN' where id = candidate;
    raise exception 'ECHEC : un candidat a changé son rôle';
  exception when insufficient_privilege then null;
  end;
  if exists (select 1 from public.profiles where id <> candidate) then
    raise exception 'ECHEC : un candidat lit les autres comptes';
  end if;

  perform set_config('request.jwt.claim.sub', boss::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', boss, 'role', 'authenticated')::text, true);
  insert into public.shared_contents (key, kind, payload) values ('verification', 'program', '{}');
  insert into public.premium_plans (name, duration_days, price) values ('Verification', 30, 2000);
  perform set_config('role', 'anon', true);
  if not exists (select 1 from public.shared_contents where key = 'verification') then
    raise exception 'ECHEC : contenu publié invisible sans compte';
  end if;

  -- Formations : session, demande, validation.
  perform set_config('role', 'authenticated', true);
  perform set_config('request.jwt.claim.sub', trainer::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', trainer, 'role', 'authenticated')::text, true);
  session := public.create_training_session('Verification', 'PRO', 'OFFICIER', 0);
  perform public.set_training_session_status(session, 'OPEN');
  select s.code into code from public.training_sessions s where s.id = session;
  insert into public.announcements (title) values ('Verification');

  perform set_config('request.jwt.claim.sub', candidate::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', candidate, 'role', 'authenticated')::text, true);
  item := public.request_training_enrollment(code);
  if exists (select 1 from public.announcements where title = 'Verification') then
    raise exception 'ECHEC : annonce visible avant validation';
  end if;

  perform set_config('request.jwt.claim.sub', trainer::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', trainer, 'role', 'authenticated')::text, true);
  perform public.review_training_enrollment(item, true, true);

  -- Forum : général, puis groupe réservé aux inscrits.
  perform set_config('request.jwt.claim.sub', candidate::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', candidate, 'role', 'authenticated')::text, true);
  perform public.create_forum_post('Bonjour', 'Verification');
  perform public.create_forum_post('Verification groupe', null, session);
  select p.id into plan from public.premium_plans p where p.name = 'Verification';
  item := public.request_premium(plan);

  perform set_config('request.jwt.claim.sub', other::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', other, 'role', 'authenticated')::text, true);
  if not exists (select 1 from public.forum_posts where title = 'Verification') then
    raise exception 'ECHEC : sujet du forum invisible';
  end if;
  if exists (select 1 from public.forum_posts where body = 'Verification groupe')
     or exists (select 1 from public.training_enrollments)
     or exists (select 1 from public.premium_subscriptions) then
    raise exception 'ECHEC : données d''une autre personne visibles';
  end if;

  -- Premium et annonce validés par l'administrateur.
  perform set_config('request.jwt.claim.sub', boss::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', boss, 'role', 'authenticated')::text, true);
  perform public.review_premium_request(item, true);
  perform public.review_announcement(a.id, true)
    from public.announcements a where a.title = 'Verification';

  perform set_config('request.jwt.claim.sub', candidate::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', candidate, 'role', 'authenticated')::text, true);
  if not exists (select 1 from public.premium_subscriptions where status = 'ACTIVE') then
    raise exception 'ECHEC : Premium non activé';
  end if;
  if not exists (select 1 from public.announcements where title = 'Verification') then
    raise exception 'ECHEC : annonce validée invisible';
  end if;

  -- Formateurs : fiche publique, demande d'association, membre.
  perform set_config('request.jwt.claim.sub', trainer::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', trainer, 'role', 'authenticated')::text, true);
  perform public.save_my_trainer_card('{"city":"Verification","phone":"0","listed":true}');

  perform set_config('request.jwt.claim.sub', candidate::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', candidate, 'role', 'authenticated')::text, true);
  if not exists (select 1 from public.public_trainers() t where t.id = trainer and t.phone = '') then
    raise exception 'ECHEC : fiche du formateur absente ou téléphone montré';
  end if;
  item := public.request_trainer_link(trainer);

  perform set_config('request.jwt.claim.sub', trainer::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', trainer, 'role', 'authenticated')::text, true);
  perform public.review_trainer_link(item, true);
  if not exists (select 1 from public.my_members() m where m.id = item and m.status = 'ACCEPTED') then
    raise exception 'ECHEC : membre absent';
  end if;

  raise exception 'VERIFICATION REUSSIE, rien n''est enregistré';
end;
$$;
