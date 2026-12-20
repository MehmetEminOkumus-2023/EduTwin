alter table public.profiles add column if not exists email text;
alter table public.profiles alter column age drop not null;
alter table public.profiles add column if not exists guardian_email text;
alter table public.profiles add column if not exists parent_consent_status text not null default 'not_required'
  check (parent_consent_status in ('not_required','pending','approved'));

update public.profiles
set parent_consent_status = 'pending',
    status = case when status = 'onaylı' then 'bekliyor' else status end
where age < 18 and parent_consent_status <> 'approved';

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

create or replace function public.is_active() returns boolean
language sql stable security definer set search_path = public as $$
  select exists(
    select 1 from public.profiles
    where id = auth.uid()
      and (role = 'moderator' or (status = 'onaylı' and (age >= 18 or parent_consent_status = 'approved')))
  )
$$;

create or replace function public.is_creator() returns boolean
language sql stable security definer set search_path = public as $$
  select exists(
    select 1 from public.profiles
    where id = auth.uid() and status = 'onaylı' and creator_status = 'aktif'
      and (age >= 18 or parent_consent_status = 'approved')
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
  guardian text;
begin
  if new.raw_user_meta_data ? 'nick' then
    if coalesce(new.raw_user_meta_data->>'aydinlatma','') <> 'true' then
      raise exception 'aydinlatma metni onayi gerekli';
    end if;
    student_age := (new.raw_user_meta_data->>'age')::int;
    guardian := lower(trim(coalesce(new.raw_user_meta_data->>'guardian_email','')));
    if student_age < 15 then raise exception '15 yaş altı kayıt olamaz'; end if;
    if student_age < 18 and (
      guardian = ''
      or guardian !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$'
      or guardian = lower(new.email)
    ) then
      raise exception '18 yaş altı için farklı bir veli e-postası gerekli';
    end if;
    insert into public.profiles(id, nick, email, age, grade, guardian_email, parent_consent_status)
    values (
      new.id,
      new.raw_user_meta_data->>'nick',
      lower(coalesce(new.email, '')),
      student_age,
      coalesce(new.raw_user_meta_data->>'grade', 'Diğer'),
      case when student_age < 18 then guardian else null end,
      case when student_age < 18 then 'pending' else 'not_required' end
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
  if p_status = 'onaylı' and exists(
    select 1 from public.profiles
    where id = p_user and role = 'ogrenci' and age < 18 and parent_consent_status <> 'approved'
  ) then raise exception 'veli onayı gerekli'; end if;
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
$$;

create or replace function public.login_email_by_nick(p_nick text) returns text
language sql stable security definer set search_path = public as $$
  select email from public.profiles where lower(nick)=lower(p_nick) limit 1
$$;

alter table public.contents
  add column if not exists youtube_video_id text
  check (youtube_video_id is null or youtube_video_id ~ '^[A-Za-z0-9_-]{11}$');

create or replace view public.contents_feed as
select c.id, c.type, c.cat, c.title, c.summary, c.body, c.questions, c.status, c.created_at,
       c.author_id, p.nick as author_nick,
       coalesce(a.n_all, 0) as n_all, coalesce(a.n, 0) as n, coalesce(a.mean_g, 0) as mean_g,
       coalesce(r.m, 0) as m, coalesce(r.mean_r, 0) as mean_r,
       c.youtube_video_id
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
