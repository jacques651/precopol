-- PRECO-PN · documents remis par le formateur aux inscrits d'une session.
--
-- La liste est dans une table, les fichiers dans un espace privé de Supabase
-- Storage, rangés par session : <session>/<document>.<extension>.

create table public.training_documents (
  id         uuid primary key,
  session_id uuid not null references public.training_sessions (id) on delete cascade,
  title      text not null check (char_length(btrim(title)) between 1 and 160),
  kind       text not null check (kind in ('SUJET', 'CORRIGE', 'SUPPORT')),
  extension  text not null check (extension in ('pdf', 'doc', 'docx', 'jpg', 'jpeg', 'png')),
  created_at timestamptz not null default now()
);
create index training_documents_session_idx on public.training_documents (session_id);

alter table public.training_documents enable row level security;
revoke all on public.training_documents from public, anon, authenticated;
grant select, delete on public.training_documents to authenticated;
grant insert (id, session_id, title, kind, extension)
  on public.training_documents to authenticated;

-- Lecture : formateur de la session et inscrits dont l'accès est ouvert.
create policy training_documents_select on public.training_documents
  for select to authenticated using (private.can_read_session_forum(session_id));
create policy training_documents_insert on public.training_documents
  for insert to authenticated with check (private.leads_session(session_id));
create policy training_documents_delete on public.training_documents
  for delete to authenticated using (private.leads_session(session_id));

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('formations', 'formations', false, 10485760, array[
  'application/pdf', 'application/msword', 'image/jpeg', 'image/png',
  'application/vnd.openxmlformats-officedocument.wordprocessingml.document']);

-- Session désignée par le chemin du fichier, ou null si le chemin est autre.
create function private.session_of_file(path text) returns uuid
language sql immutable set search_path = ''
as $$
  select case when path ~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}/[0-9a-f-]{36}\.[a-z]{3,4}$'
              then split_part(path, '/', 1)::uuid end;
$$;
revoke all on function private.session_of_file(text) from public, anon;
grant execute on function private.session_of_file(text) to authenticated;

create policy formations_files_select on storage.objects
  for select to authenticated
  using (bucket_id = 'formations'
         and private.can_read_session_forum(private.session_of_file(name)));
create policy formations_files_insert on storage.objects
  for insert to authenticated
  with check (bucket_id = 'formations'
              and private.leads_session(private.session_of_file(name)));
create policy formations_files_delete on storage.objects
  for delete to authenticated
  using (bucket_id = 'formations'
         and private.leads_session(private.session_of_file(name)));
