alter table public.profiles add column if not exists email text;
alter table public.profiles alter column age drop not null;
alter table public.profiles add column if not exists guardian_email text;
alter table public.profiles add column if not exists parent_consent_status text not null default 'not_required'
  check (parent_consent_status in ('not_required','pending','approved'));

alter table public.consents drop constraint if exists consents_kind_check;
alter table public.consents add constraint consents_kind_check
  check (kind in ('aydinlatma','acik_riza','veli_bildirimi','veli_onayi','veli_hesap_onayi','moderator_karari','riza_geri_cekme'));

create table if not exists public.parent_consent_requests (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references auth.users(id) on delete cascade,
  guardian_email text not null,
  token_hash text not null unique check (token_hash ~ '^[0-9a-f]{64}$'),
  expires_at timestamptz not null,
  consumed_at timestamptz,
  created_at timestamptz not null default now()
);
alter table public.parent_consent_requests enable row level security;
revoke all on public.parent_consent_requests from anon, authenticated;
grant select, update on public.profiles to service_role;
grant select, insert, update on public.parent_consent_requests to service_role;

create table if not exists public.reserved_nicks (
  nick text primary key check (nick = lower(nick) and nick ~ '^[a-z0-9_.]{3,20}$'),
  reason text not null,
  reserved_at timestamptz not null default now()
);
insert into public.reserved_nicks(nick, reason)
values ('edubot', 'Akif persona; EduTwin AI content account')
on conflict (nick) do nothing;
alter table public.reserved_nicks enable row level security;
revoke all on public.reserved_nicks from public, anon, authenticated;

create or replace function public.is_active() returns boolean
language sql stable security definer set search_path = public as $$
  select exists(
    select 1 from public.profiles
    where id = auth.uid()
      and (role = 'moderator' or status = 'onaylı')
  )
$$;

create or replace function public.is_creator() returns boolean
language sql stable security definer set search_path = public as $$
  select exists(
    select 1 from public.profiles
    where id = auth.uid() and status = 'onaylı' and creator_status = 'aktif'
  )
$$;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'profiles_age_role_check'
      and conrelid = 'public.profiles'::regclass
  ) then
    alter table public.profiles
      add constraint profiles_age_role_check check (age is not null or role = 'moderator');
  end if;
end $$;

update public.profiles p
set email = lower(u.email)
from auth.users u
where p.id = u.id and coalesce(p.email, '') = '';

create unique index if not exists profiles_email_lower
on public.profiles (lower(email)) where email is not null;

create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  student_age int;
begin
  if new.raw_user_meta_data ? 'nick' then
    if coalesce(new.raw_user_meta_data->>'aydinlatma','') <> 'true' then
      raise exception 'aydinlatma metni onayi gerekli';
    end if;
    student_age := (new.raw_user_meta_data->>'age')::int;
    if student_age < 15 then raise exception '15 yaş altı kayıt olamaz'; end if;
    if exists(select 1 from public.reserved_nicks where nick = lower(new.raw_user_meta_data->>'nick')) then
      raise exception 'takma ad rezerve';
    end if;
    insert into public.profiles(id, nick, email, age, grade, guardian_email, parent_consent_status)
    values (
      new.id,
      new.raw_user_meta_data->>'nick',
      lower(coalesce(new.email, '')),
      student_age,
      coalesce(new.raw_user_meta_data->>'grade', 'Diğer'),
      null,
      'not_required'
    );
    insert into public.consents(user_id, kind, note)
    values (new.id, 'aydinlatma', 'kayıt sırasında');
  end if;
  return new;
end;
$$;

create or replace function public.mod_set_account(p_user uuid, p_status text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_mod() then raise exception 'yetkisiz'; end if;
  if p_status not in ('onaylı','reddedildi') then raise exception 'geçersiz durum'; end if;
  update public.profiles set status = p_status where id = p_user and role = 'ogrenci';
  insert into public.consents(user_id, kind, note) values (p_user, 'moderator_karari', 'Hesap ' || p_status);
end $$;

create or replace function public.confirm_parent_consent(p_token_hash text) returns void
language plpgsql security definer set search_path = public as $$
declare
  req public.parent_consent_requests;
  student public.profiles;
begin
  if p_token_hash !~ '^[0-9a-f]{64}$' then raise exception 'geçersiz onay bağlantısı'; end if;
  select * into req
  from public.parent_consent_requests
  where token_hash = p_token_hash and consumed_at is null and expires_at > now()
  for update;
  if req.id is null then raise exception 'onay bağlantısı geçersiz veya süresi dolmuş'; end if;

  select * into student from public.profiles where id = req.student_id for update;
  if student.id is null or student.age >= 18
     or student.guardian_email is distinct from req.guardian_email
     or student.parent_consent_status <> 'pending' then
    raise exception 'veli onayı için başvuru bulunamadı';
  end if;

  update public.profiles set parent_consent_status = 'approved' where id = student.id;
  update public.parent_consent_requests set consumed_at = now() where id = req.id;
  insert into public.consents(user_id, kind, note)
  values (student.id, 'veli_hesap_onayi', 'Veli onayı doğrulandı e-posta bağlantısıyla');
end $$;

create or replace function public.nick_available(p_nick text) returns boolean
language sql stable security definer set search_path = public as $$
  select not exists(select 1 from public.profiles where lower(nick) = lower(p_nick))
    and not exists(select 1 from public.reserved_nicks where lower(nick) = lower(p_nick))
$$;

create or replace function public.login_email_by_nick(p_nick text) returns text
language sql stable security definer set search_path = public as $$
  select email from public.profiles where lower(nick)=lower(p_nick) limit 1
$$;

alter table public.contents
  add column if not exists author_display_name text
  check (author_display_name is null or author_display_name = 'EduBot');

alter table public.contents
  add column if not exists youtube_video_id text
  check (youtube_video_id is null or youtube_video_id ~ '^[A-Za-z0-9_-]{11}$');

alter table public.contents add column if not exists image_url text;
alter table public.contents add column if not exists image_alt text;
alter table public.contents add column if not exists image_credit text;
create unique index if not exists contents_edubot_title_unique
  on public.contents(title) where author_display_name = 'EduBot';

create or replace view public.contents_feed as
select c.id, c.type, c.cat, c.title, c.summary, c.body, c.questions, c.status, c.created_at,
       c.author_id, coalesce(c.author_display_name, p.nick) as author_nick,
       coalesce(a.n_all, 0) as n_all, coalesce(a.n, 0) as n, coalesce(a.mean_g, 0) as mean_g,
       coalesce(r.m, 0) as m, coalesce(r.mean_r, 0) as mean_r,
       c.youtube_video_id, c.image_url, c.image_alt, c.image_credit
from public.contents c
join public.profiles p on p.id = c.author_id
left join (
  select content_id,
         count(*) as n_all,
         count(*) filter (where pre < 1) as n,
         avg(greatest(-1, least(1, (post - pre) / nullif(1 - pre, 0)))) filter (where pre < 1) as mean_g
  from public.attempts group by content_id
) a on a.content_id = c.id
left join (
  select content_id, count(*) as m, avg((dogruluk + anlasilirlik + kaynak) / 3.0) as mean_r
  from public.reviews group by content_id
) r on r.content_id = c.id
where c.author_id = auth.uid() or public.is_mod() or (c.status = 'onaylı' and public.is_active());

drop policy if exists contents_insert on public.contents;
create policy contents_insert on public.contents for insert to authenticated
  with check (author_id = auth.uid() and status = 'bekliyor' and public.is_creator() and author_display_name is null);

create table if not exists public.moderator_applications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  email text not null,
  summary text not null check (char_length(summary) between 50 and 3000),
  cv_path text not null,
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  reviewed_by uuid references auth.users(id) on delete set null,
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);

create unique index if not exists moderator_applications_one_pending
on public.moderator_applications(user_id) where status='pending';

alter table public.moderator_applications enable row level security;
drop policy if exists moderator_applications_select on public.moderator_applications;
create policy moderator_applications_select on public.moderator_applications for select to authenticated
  using (user_id = auth.uid() or public.is_mod());
drop policy if exists moderator_applications_insert on public.moderator_applications;
create policy moderator_applications_insert on public.moderator_applications for insert to authenticated
  with check (
    user_id = auth.uid()
    and lower(email) = lower(coalesce(auth.jwt()->>'email',''))
    and status = 'pending'
    and cv_path like auth.uid()::text || '/%'
    and not exists(
      select 1 from public.moderator_applications a
      where a.user_id = auth.uid() and a.status = 'pending'
    )
  );

create or replace function public.mod_review_application(p_application uuid, p_status text) returns void
language plpgsql security definer set search_path = public as $$
declare app public.moderator_applications;
begin
  if not public.is_mod() then raise exception 'yetkisiz'; end if;
  if p_status not in ('approved','rejected') then raise exception 'geçersiz durum'; end if;

  select * into app from public.moderator_applications
  where id = p_application and status = 'pending'
  for update;
  if app.id is null then raise exception 'başvuru bulunamadı veya daha önce incelendi'; end if;

  if p_status = 'approved' then
    insert into public.profiles(id, nick, email, age, grade, role, status)
    values (
      app.user_id,
      'mod_' || left(replace(app.user_id::text, '-', ''), 16),
      lower(app.email),
      null,
      'Diğer',
      'moderator',
      'onaylı'
    )
    on conflict (id) do update
      set role = 'moderator', status = 'onaylı',
          email = coalesce(profiles.email, excluded.email);
  end if;

  update public.moderator_applications
  set status = p_status, reviewed_by = auth.uid(), reviewed_at = now()
  where id = app.id;
end $$;

revoke all on public.moderator_applications from anon, authenticated;
grant select, insert on public.moderator_applications to authenticated;
revoke execute on function public.mod_review_application(uuid,text) from public, anon;
grant execute on function public.mod_review_application(uuid,text) to authenticated;
revoke execute on function public.confirm_parent_consent(text) from public, anon, authenticated;
grant execute on function public.confirm_parent_consent(text) to service_role;
revoke execute on function public.nick_available(text), public.login_email_by_nick(text) from public, anon;
grant execute on function public.nick_available(text), public.login_email_by_nick(text) to anon, authenticated;
grant select on public.contents_feed, public.my_xp to authenticated;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'moderator-cvs',
  'moderator-cvs',
  false,
  5242880,
  array['application/pdf','application/msword','application/vnd.openxmlformats-officedocument.wordprocessingml.document']
)
on conflict (id) do update
set public = false,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists moderator_cv_insert_own on storage.objects;
create policy moderator_cv_insert_own on storage.objects for insert to authenticated
  with check (bucket_id = 'moderator-cvs' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists moderator_cv_select_owner_or_mod on storage.objects;
create policy moderator_cv_select_owner_or_mod on storage.objects for select to authenticated
  using (
    bucket_id = 'moderator-cvs'
    and ((storage.foldername(name))[1] = auth.uid()::text or public.is_mod())
  );
drop policy if exists moderator_cv_delete_own on storage.objects;
create policy moderator_cv_delete_own on storage.objects for delete to authenticated
  using (bucket_id = 'moderator-cvs' and (storage.foldername(name))[1] = auth.uid()::text);

create table if not exists public.content_comments (
  id uuid primary key default gen_random_uuid(),
  content_id uuid not null references public.contents(id) on delete cascade,
  author_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  author_nick text not null,
  body text not null check (char_length(btrim(body)) between 2 and 500),
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  moderated_by uuid references auth.users(id) on delete set null,
  moderated_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists content_comments_content_status_created
  on public.content_comments(content_id, status, created_at);

create table if not exists public.content_comment_reports (
  id uuid primary key default gen_random_uuid(),
  comment_id uuid not null references public.content_comments(id) on delete cascade,
  reporter_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  reason text not null check (char_length(btrim(reason)) between 3 and 300),
  status text not null default 'pending' check (status in ('pending','reviewed')),
  reviewed_by uuid references auth.users(id) on delete set null,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  unique(comment_id, reporter_id)
);

create table if not exists public.support_threads (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'open' check (status in ('open','closed')),
  created_at timestamptz not null default now()
);
create unique index if not exists support_one_open_thread_per_student
  on public.support_threads(student_id) where status = 'open';

create table if not exists public.support_messages (
  id uuid primary key default gen_random_uuid(),
  thread_id uuid not null references public.support_threads(id) on delete cascade,
  sender_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 2000),
  created_at timestamptz not null default now()
);
create index if not exists support_messages_thread_created on public.support_messages(thread_id, created_at);

alter table public.content_comments enable row level security;
alter table public.content_comment_reports enable row level security;
alter table public.support_threads enable row level security;
alter table public.support_messages enable row level security;

create or replace function public.set_content_comment_author_nick() returns trigger
language plpgsql set search_path = public as $$
begin
  select nick into new.author_nick from public.profiles where id = new.author_id;
  if new.author_nick is null then raise exception 'yorum yazarı bulunamadı'; end if;
  return new;
end $$;
drop trigger if exists content_comment_author_nick on public.content_comments;
create trigger content_comment_author_nick
before insert on public.content_comments
for each row execute function public.set_content_comment_author_nick();

drop policy if exists content_comments_select on public.content_comments;
create policy content_comments_select on public.content_comments for select to authenticated
  using (
    author_id = auth.uid()
    or public.is_mod()
    or (
      status = 'approved'
      and public.is_active()
      and exists(select 1 from public.contents c where c.id = content_id and c.status = 'onaylı')
    )
  );
drop policy if exists content_comments_insert on public.content_comments;
create policy content_comments_insert on public.content_comments for insert to authenticated
  with check (
    author_id = auth.uid()
    and status = 'pending'
    and public.is_active()
    and exists(
      select 1 from public.contents c
      where c.id = content_id and c.status = 'onaylı' and c.author_id <> auth.uid()
    )
    and exists(
      select 1 from public.attempts a
      where a.user_id = auth.uid() and a.content_id = content_comments.content_id
    )
  );
drop policy if exists content_comments_mod_update on public.content_comments;
create policy content_comments_mod_update on public.content_comments for update to authenticated
  using (public.is_mod()) with check (public.is_mod());

drop policy if exists content_comment_reports_select on public.content_comment_reports;
create policy content_comment_reports_select on public.content_comment_reports for select to authenticated
  using (reporter_id = auth.uid() or public.is_mod());
drop policy if exists content_comment_reports_insert on public.content_comment_reports;
create policy content_comment_reports_insert on public.content_comment_reports for insert to authenticated
  with check (
    reporter_id = auth.uid()
    and public.is_active()
    and exists(
      select 1 from public.content_comments c
      where c.id = comment_id and c.status = 'approved' and c.author_id <> auth.uid()
    )
  );
drop policy if exists content_comment_reports_mod_update on public.content_comment_reports;
create policy content_comment_reports_mod_update on public.content_comment_reports for update to authenticated
  using (public.is_mod()) with check (public.is_mod());

drop policy if exists support_threads_select on public.support_threads;
create policy support_threads_select on public.support_threads for select to authenticated
  using (student_id = auth.uid() or public.is_mod());
drop policy if exists support_threads_insert on public.support_threads;
create policy support_threads_insert on public.support_threads for insert to authenticated
  with check (student_id = auth.uid() and status = 'open' and public.is_active());
drop policy if exists support_threads_mod_update on public.support_threads;
create policy support_threads_mod_update on public.support_threads for update to authenticated
  using (public.is_mod()) with check (public.is_mod());

drop policy if exists support_messages_select on public.support_messages;
create policy support_messages_select on public.support_messages for select to authenticated
  using (
    public.is_mod()
    or exists(
      select 1 from public.support_threads t
      where t.id = thread_id and t.student_id = auth.uid()
    )
  );
drop policy if exists support_messages_insert on public.support_messages;
create policy support_messages_insert on public.support_messages for insert to authenticated
  with check (
    sender_id = auth.uid()
    and public.is_active()
    and exists(
      select 1 from public.support_threads t
      where t.id = thread_id and t.status = 'open'
        and (t.student_id = auth.uid() or public.is_mod())
    )
  );

revoke all on public.content_comments, public.content_comment_reports,
  public.support_threads, public.support_messages from public, anon, authenticated;
grant select, insert, update on public.content_comments, public.content_comment_reports to authenticated;
grant select, insert, update on public.support_threads to authenticated;
grant select, insert on public.support_messages to authenticated;
