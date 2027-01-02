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

  -- Médiathèque : une proposition cachée, puis acceptée.
  perform set_config('request.jwt.claim.sub', candidate::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', candidate, 'role', 'authenticated')::text, true);
  item := gen_random_uuid();
  perform public.add_library_file(item,
    (select s.id from public.library_sections s order by s.position limit 1),
    'Verification', 'pdf', 1000);
  insert into storage.objects (bucket_id, name, metadata)
  values ('mediatheque', item || '.pdf', '{"size":1000}');
  perform public.confirm_library_file(item);

  perform set_config('request.jwt.claim.sub', trainer::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', trainer, 'role', 'authenticated')::text, true);
  if exists (select 1 from public.library_files where id = item)
     or exists (select 1 from storage.objects where name = item || '.pdf') then
    raise exception 'ECHEC : proposition visible avant l''accord';
  end if;

  perform set_config('request.jwt.claim.sub', boss::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', boss, 'role', 'authenticated')::text, true);
  perform public.review_library_file(item, true);

  perform set_config('request.jwt.claim.sub', trainer::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', trainer, 'role', 'authenticated')::text, true);
  if not exists (select 1 from storage.objects where name = item || '.pdf') then
    raise exception 'ECHEC : fichier accepté invisible';
  end if;
  update public.library_files set title = 'Autre' where id = item;
  if exists (select 1 from public.library_files where title = 'Autre') then
    raise exception 'ECHEC : un formateur a modifié le fichier d''une autre personne';
  end if;

  -- Médiathèque d'un formateur : ses membres la lisent, pas l'administrateur.
  insert into public.library_sections (name, trainer_id)
  values ('Verification', trainer) returning id into item;
  perform set_config('request.jwt.claim.sub', candidate::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', candidate, 'role', 'authenticated')::text, true);
  if not exists (select 1 from public.library_sections where id = item) then
    raise exception 'ECHEC : médiathèque du formateur invisible pour son membre';
  end if;
  perform set_config('request.jwt.claim.sub', boss::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', boss, 'role', 'authenticated')::text, true);
  if exists (select 1 from public.library_sections where id = item) then
    raise exception 'ECHEC : médiathèque du formateur visible par l''administrateur';
  end if;

  -- Contenus d'un formateur : ses membres les lisent sans rien y changer.
  perform set_config('request.jwt.claim.sub', trainer::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', trainer, 'role', 'authenticated')::text, true);
  insert into public.library_sections (name, trainer_id, space)
  values ('Verification', trainer, 'COURSES') returning id into item;
  insert into public.library_items (section_id, space, title, body)
  values (item, 'COURSES', 'Verification', '{"text":"Verification"}') returning id into item;
  update public.library_items set title = 'Verification 2' where id = item;
  perform set_config('request.jwt.claim.sub', candidate::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', candidate, 'role', 'authenticated')::text, true);
  update public.library_items set title = 'Autre' where id = item;
  delete from public.library_items where id = item;
  if not exists (select 1 from public.library_items where title = 'Verification 2') then
    raise exception 'ECHEC : contenu du formateur invisible ou modifié par son membre';
  end if;
  perform set_config('request.jwt.claim.sub', other::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', other, 'role', 'authenticated')::text, true);
  if exists (select 1 from public.library_items) then
    raise exception 'ECHEC : contenu du formateur visible par une autre personne';
  end if;
  perform set_config('request.jwt.claim.sub', boss::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', boss, 'role', 'authenticated')::text, true);
  if exists (select 1 from public.library_items) then
    raise exception 'ECHEC : contenu du formateur visible par l''administrateur';
  end if;

  -- Premium : cours et fichier réservés, questions à l'administrateur. Le
  -- candidat est abonné, l'autre personne ne l'est pas.
  insert into public.shared_contents (key, kind, payload) values
    ('verification-cours', 'knowledge', '{"title":"T","content":"C","is_premium":1}');
  select f.id into item from public.library_files f where f.title = 'Verification';
  perform public.set_library_premium(item, true);
  perform set_config('request.jwt.claim.sub', other::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', other, 'role', 'authenticated')::text, true);
  if exists (select 1 from public.shared_contents where key = 'verification-cours' and payload ? 'content')
     or exists (select 1 from public.premium_contents)
     or exists (select 1 from storage.objects where name = item || '.pdf') then
    raise exception 'ECHEC : contenu Premium visible sans abonnement';
  end if;
  begin
    perform public.ask_admin('Verification', 'Verification');
    raise exception 'ECHEC : question acceptée sans abonnement';
  exception when raise_exception then
    if sqlerrm like 'ECHEC%' then raise; end if;
  end;
  perform set_config('request.jwt.claim.sub', candidate::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', candidate, 'role', 'authenticated')::text, true);
  if not exists (select 1 from public.premium_contents where key = 'verification-cours')
     or not exists (select 1 from storage.objects where name = item || '.pdf') then
    raise exception 'ECHEC : contenu Premium refusé à un abonné';
  end if;
  item := public.ask_admin('Verification', 'Verification');
  perform set_config('request.jwt.claim.sub', boss::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', boss, 'role', 'authenticated')::text, true);
  perform public.answer_admin_question(item, 'Verification');

  perform public.save_premium_payment_info('Verification', '[{"name":"Verification"}]');

  -- Conditions du formateur : le numéro n'arrive qu'à ses candidats.
  perform set_config('request.jwt.claim.sub', trainer::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', trainer, 'role', 'authenticated')::text, true);
  perform public.save_my_trainer_terms('Verification', '[{"name":"Verification","number":"70"}]');
  perform public.save_my_trainer_prices('[{"name":"Verification","days":7,"price":500}]');
  if exists (select 1 from public.admin_questions) then
    raise exception 'ECHEC : question d''une autre personne visible';
  end if;
  perform set_config('request.jwt.claim.sub', other::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', other, 'role', 'authenticated')::text, true);
  if not exists (select 1 from public.trainer_terms(trainer) t
      where t.conditions = 'Verification' and not t.payment_methods @> '[{"number":"70"}]'
        and t.prices @> '[{"days":7,"price":500}]') then
    raise exception 'ECHEC : conditions absentes ou numéro montré';
  end if;
  perform set_config('request.jwt.claim.sub', candidate::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', candidate, 'role', 'authenticated')::text, true);
  if not exists (select 1 from public.trainer_terms(trainer) t
      where t.payment_methods @> '[{"number":"70"}]') then
    raise exception 'ECHEC : numéro caché à un membre';
  end if;

  -- Abonnement du formateur : son espace se ferme, puis se rouvre une fois payé.
  perform set_config('request.jwt.claim.sub', boss::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', boss, 'role', 'authenticated')::text, true);
  insert into public.premium_plans (name, duration_days, price, audience)
  values ('Verification formateur', 30, 5000, 'FORMATEUR') returning id into plan;
  update public.payment_settings set trainer_trial_days = 0 where only_row;
  perform set_config('request.jwt.claim.sub', trainer::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', trainer, 'role', 'authenticated')::text, true);
  begin
    perform public.save_my_trainer_prices('[]');
    raise exception 'ECHEC : formateur sans abonnement encore ouvert';
  exception when others then
    if sqlerrm like 'ECHEC%' then raise; end if;
  end;
  if not exists (select 1 from public.training_sessions where id = session) then
    raise exception 'ECHEC : formateur sans abonnement privé de ses données';
  end if;
  item := public.request_premium(plan);
  perform set_config('request.jwt.claim.sub', boss::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', boss, 'role', 'authenticated')::text, true);
  perform public.review_premium_request(item, true);
  perform set_config('request.jwt.claim.sub', trainer::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', trainer, 'role', 'authenticated')::text, true);
  perform public.save_my_trainer_prices('[]');

  -- Tableau de bord : l'administrateur seul.
  begin
    perform public.admin_dashboard();
    raise exception 'ECHEC : tableau de bord administrateur lu par un formateur';
  exception when insufficient_privilege then null;
  end;
  perform set_config('request.jwt.claim.sub', boss::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', boss, 'role', 'authenticated')::text, true);
  if (public.admin_dashboard() ->> 'revenue_month')::numeric < 7000
     or jsonb_array_length(public.admin_dashboard() -> 'weeks') <> 8 then
    raise exception 'ECHEC : chiffres du tableau de bord';
  end if;

  raise exception 'VERIFICATION REUSSIE, rien n''est enregistré';
end;
$$;
