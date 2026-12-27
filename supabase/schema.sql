-- EduTwin: Supabase (Postgres) şeması
-- Supabase panelinde SQL Editor'e yapıştırıp bir kez çalıştırın.
-- Önce Authentication > Providers > Email bölümünü kontrol edin.
-- Yeni kayıtlar gerçek e-posta ve takma ad kullanır; giriş e-posta veya takma adla yapılabilir.

-- ========== Tablolar ==========
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  nick text not null check (nick ~ '^[A-Za-z0-9_.]{3,20}$'),
  email text,
  age int check (age between 15 and 30),                   -- 15 yaş altı veritabanı düzeyinde reddedilir
  grade text not null default 'Diğer',
  role text not null default 'ogrenci' check (role in ('ogrenci','moderator')),
  status text not null default 'bekliyor' check (status in ('bekliyor','onaylı','reddedildi')),
  creator_status text not null default 'yok' check (creator_status in ('yok','veli','incelemede','aktif','reddedildi')),
  veli_ad text,
  veli_iletisim text,
  guardian_email text,
  parent_consent_status text not null default 'not_required'
    check (parent_consent_status in ('not_required','pending','approved')),
  req_at timestamptz not null default now(),
  constraint profiles_age_role_check check (age is not null or role = 'moderator')
);
create unique index profiles_nick_lower on public.profiles (lower(nick));
create unique index profiles_email_lower on public.profiles (lower(email)) where email is not null;

create table public.reserved_nicks (
  nick text primary key check (nick = lower(nick) and nick ~ '^[a-z0-9_.]{3,20}$'),
  reason text not null,
  reserved_at timestamptz not null default now()
);
insert into public.reserved_nicks(nick, reason) values ('edubot', 'Akif persona; EduTwin AI content account');

create table public.moderator_applications (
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
create unique index moderator_applications_one_pending
on public.moderator_applications(user_id) where status='pending';

create table public.parent_consent_requests (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references auth.users(id) on delete cascade,
  guardian_email text not null,
  token_hash text not null unique check (token_hash ~ '^[0-9a-f]{64}$'),
  expires_at timestamptz not null,
  consumed_at timestamptz,
  created_at timestamptz not null default now()
);

create table public.consents (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('aydinlatma','acik_riza','veli_bildirimi','veli_onayi','veli_hesap_onayi','moderator_karari','riza_geri_cekme')),
  version int not null default 1,
  note text,
  created_at timestamptz not null default now()
);

create table public.contents (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references public.profiles(id) on delete cascade,
  type text not null check (type in ('video','blog','test')),
  cat text not null check (cat in ('ders','hobi','spor','kisisel')),
  title text not null check (char_length(title) between 4 and 90),
  summary text not null check (char_length(summary) between 4 and 140),
  body jsonb not null,
  author_display_name text check (author_display_name is null or author_display_name = 'EduBot'),
  youtube_video_id text check (youtube_video_id is null or youtube_video_id ~ '^[A-Za-z0-9_-]{11}$'),
  image_url text,
  image_alt text,
  image_credit text,
  learning_outcome text,
  framework_focus text,
  learning_path_slug text,
  learning_path_title text,
  learning_path_summary text,
  learning_path_level text,
  learning_path_order int,
  questions jsonb not null check (jsonb_typeof(questions)='array' and jsonb_array_length(questions)>=6 and jsonb_array_length(questions)%2=0),
  status text not null default 'bekliyor' check (status in ('bekliyor','onaylı','reddedildi')),
  constraint contents_learning_metadata_check check (
    (learning_outcome is null and framework_focus is null)
    or (
      learning_outcome is not null
      and char_length(btrim(learning_outcome)) between 10 and 240
      and framework_focus is not null
      and framework_focus in ('kavramsal_beceri','alan_becerisi','okuryazarlik','sosyal_duygusal','egilim','erdem_deger_eylem','belirtilmedi')
    )
  ),
  constraint contents_learning_path_check check (
    (
      learning_path_slug is null and learning_path_title is null
      and learning_path_summary is null and learning_path_level is null and learning_path_order is null
    )
    or (
      learning_path_slug is not null
      and learning_path_slug ~ '^[a-z0-9-]{3,60}$'
      and learning_path_title is not null
      and char_length(btrim(learning_path_title)) between 4 and 90
      and learning_path_summary is not null
      and char_length(btrim(learning_path_summary)) between 10 and 240
      and learning_path_level is not null
      and learning_path_level in ('baslangic','orta','ileri')
      and learning_path_order is not null
      and learning_path_order between 1 and 99
      and author_display_name is not null
      and author_display_name = 'EduBot'
    )
  ),
  created_at timestamptz not null default now()
);
create unique index contents_edubot_title_unique
  on public.contents(title) where author_display_name = 'EduBot';
create unique index contents_learning_path_order_unique
  on public.contents(learning_path_slug, learning_path_order) where learning_path_slug is not null;

create table public.attempts (
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  content_id uuid not null references public.contents(id) on delete cascade,
  pre double precision not null check (pre between 0 and 1),
  post double precision not null check (post between 0 and 1),
  created_at timestamptz not null default now(),
  primary key (user_id, content_id)            -- yalnızca ilk deneme sayılır
);

create table public.learning_completions (
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  content_id uuid not null references public.contents(id) on delete cascade,
  pre double precision not null check (pre between 0 and 1),
  post double precision not null check (post between 0 and 1),
  created_at timestamptz not null default now(),
  primary key (user_id, content_id)
);

create table public.reviews (
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  content_id uuid not null references public.contents(id) on delete cascade,
  dogruluk int not null check (dogruluk between 1 and 5),
  anlasilirlik int not null check (anlasilirlik between 1 and 5),
  kaynak int not null check (kaynak between 1 and 5),
  created_at timestamptz not null default now(),
  primary key (user_id, content_id)
);

create table public.content_comments (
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
create index content_comments_content_status_created
  on public.content_comments(content_id, status, created_at);

create table public.content_comment_reports (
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

create table public.support_threads (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'open' check (status in ('open','closed')),
  created_at timestamptz not null default now()
);
create unique index support_one_open_thread_per_student
  on public.support_threads(student_id) where status = 'open';

create table public.support_messages (
  id uuid primary key default gen_random_uuid(),
  thread_id uuid not null references public.support_threads(id) on delete cascade,
  sender_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 2000),
  created_at timestamptz not null default now()
);
create index support_messages_thread_created on public.support_messages(thread_id, created_at);

create table public.social_posts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  title text not null check (char_length(btrim(title)) between 4 and 120),
  body text not null check (char_length(btrim(body)) between 1 and 3000),
  status text not null default 'published' check (status in ('published','hidden')),
  created_at timestamptz not null default now()
);
create index social_posts_feed_created on public.social_posts(status, created_at desc);

create table public.social_replies (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.social_posts(id) on delete cascade,
  author_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 1000),
  status text not null default 'published' check (status in ('published','hidden')),
  created_at timestamptz not null default now()
);
create index social_replies_post_created on public.social_replies(post_id, created_at);

create table public.social_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  post_id uuid references public.social_posts(id) on delete cascade,
  reply_id uuid references public.social_replies(id) on delete cascade,
  reason text not null check (char_length(btrim(reason)) between 3 and 300),
  status text not null default 'pending' check (status in ('pending','reviewed')),
  reviewed_by uuid references auth.users(id) on delete set null,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  check ((post_id is null) <> (reply_id is null))
);
create unique index social_reports_post_once on public.social_reports(reporter_id, post_id) where post_id is not null;
create unique index social_reports_reply_once on public.social_reports(reporter_id, reply_id) where reply_id is not null;

create table public.dm_threads (
  id uuid primary key default gen_random_uuid(),
  participant_a uuid not null references public.profiles(id) on delete cascade,
  participant_b uuid not null references public.profiles(id) on delete cascade,
  requested_by uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','accepted','rejected')),
  created_at timestamptz not null default now(),
  check (participant_a < participant_b),
  check (requested_by in (participant_a, participant_b)),
  unique(participant_a, participant_b)
);

create table public.dm_messages (
  id uuid primary key default gen_random_uuid(),
  thread_id uuid not null references public.dm_threads(id) on delete cascade,
  sender_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 2000),
  created_at timestamptz not null default now()
);
create index dm_messages_thread_created on public.dm_messages(thread_id, created_at);

create table public.user_blocks (
  blocker_id uuid not null references public.profiles(id) on delete cascade,
  blocked_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);

create table public.dm_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  message_id uuid not null references public.dm_messages(id) on delete cascade,
  reason text not null check (char_length(btrim(reason)) between 3 and 300),
  status text not null default 'pending' check (status in ('pending','reviewed')),
  reviewed_by uuid references auth.users(id) on delete set null,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  unique(message_id, reporter_id)
);

-- ========== Yardımcı fonksiyonlar (RLS içinde kullanılır) ==========
create function public.is_mod() returns boolean language sql stable security definer set search_path = public as $$
  select exists(select 1 from profiles where id = auth.uid() and role = 'moderator')
$$;
create function public.is_active() returns boolean language sql stable security definer set search_path = public as $$
  select exists(
    select 1 from profiles
    where id = auth.uid()
      and (role = 'moderator' or status = 'onaylı')
  )
$$;
create function public.is_approved_student(p_user uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists(select 1 from profiles where id = p_user and role = 'ogrenci' and status = 'onaylı')
$$;
create function public.is_creator() returns boolean language sql stable security definer set search_path = public as $$
  select exists(
    select 1 from profiles
    where id = auth.uid() and status = 'onaylı' and creator_status = 'aktif'
  )
$$;
create function public.record_learning_completion(p_content_id uuid, p_pre double precision, p_post double precision)
returns void language plpgsql security definer set search_path = public as $$
declare
  content_author uuid;
begin
  if auth.uid() is null or not exists(
    select 1 from public.profiles
    where id = auth.uid() and role = 'ogrenci' and status = 'onaylı'
  ) then
    raise exception 'onaylı öğrenci oturumu gerekli';
  end if;
  if p_pre is null or p_pre not between 0 and 1 or p_post is null or p_post not between 0 and 1 then
    raise exception 'test puanları 0 ile 1 arasında olmalı';
  end if;
  select author_id into content_author
  from public.contents
  where id = p_content_id and status = 'onaylı';
  if not found then raise exception 'onaylı eğitim bulunamadı'; end if;

  insert into public.learning_completions(user_id, content_id, pre, post)
  values (auth.uid(), p_content_id, p_pre, p_post)
  on conflict (user_id, content_id) do nothing;

  if content_author <> auth.uid() then
    insert into public.attempts(user_id, content_id, pre, post)
    values (auth.uid(), p_content_id, p_pre, p_post)
    on conflict (user_id, content_id) do nothing;
  end if;
end $$;

-- ========== Kayıt tetikleyicisi: auth.users -> profiles ==========
create function public.handle_new_user() returns trigger language plpgsql security definer set search_path = public as $$
declare
  student_age int;
begin
  if new.raw_user_meta_data ? 'nick' then               -- moderatörler panelden eklenir, metaverisi olmaz
    if coalesce(new.raw_user_meta_data->>'aydinlatma','') <> 'true' then
      raise exception 'aydinlatma metni onayi gerekli';
    end if;
    student_age := (new.raw_user_meta_data->>'age')::int;
    if student_age < 15 then raise exception '15 yaş altı kayıt olamaz'; end if;
    if exists(select 1 from public.reserved_nicks where nick = lower(new.raw_user_meta_data->>'nick')) then
      raise exception 'takma ad rezerve';
    end if;
    insert into profiles(id, nick, email, age, grade, guardian_email, parent_consent_status)
    values (
      new.id,
      new.raw_user_meta_data->>'nick',
      lower(coalesce(new.email, '')),
      student_age,
      coalesce(new.raw_user_meta_data->>'grade', 'Diğer'),
      null,
      'not_required'
    );
    insert into consents(user_id, kind, note) values (new.id, 'aydinlatma', 'kayıt sırasında');
  end if;
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

create function public.nick_available(p_nick text) returns boolean language sql stable security definer set search_path = public as $$
  select not exists(select 1 from profiles where lower(nick) = lower(p_nick))
    and not exists(select 1 from public.reserved_nicks where lower(nick) = lower(p_nick))
$$;

create function public.login_email_by_nick(p_nick text) returns text
language sql stable security definer set search_path = public as $$
  select email from profiles where lower(nick)=lower(p_nick) limit 1
$$;

-- ========== Satır düzeyinde güvenlik (RLS) ==========
alter table public.profiles enable row level security;
alter table public.moderator_applications enable row level security;
alter table public.parent_consent_requests enable row level security;
alter table public.reserved_nicks enable row level security;
alter table public.consents enable row level security;
alter table public.contents enable row level security;
alter table public.attempts enable row level security;
alter table public.reviews  enable row level security;
alter table public.content_comments enable row level security;
alter table public.content_comment_reports enable row level security;
alter table public.support_threads enable row level security;
alter table public.support_messages enable row level security;
alter table public.social_posts enable row level security;
alter table public.social_replies enable row level security;
alter table public.social_reports enable row level security;
alter table public.dm_threads enable row level security;
alter table public.dm_messages enable row level security;
alter table public.user_blocks enable row level security;
alter table public.dm_reports enable row level security;

create policy profiles_select on public.profiles for select to authenticated
  using (id = auth.uid() or public.is_mod());

create policy moderator_applications_select on public.moderator_applications for select to authenticated
  using (user_id = auth.uid() or public.is_mod());
create policy moderator_applications_insert on public.moderator_applications for insert to authenticated
  with check (
    user_id = auth.uid()
    and lower(email) = lower(coalesce(auth.jwt()->>'email',''))
    and status = 'pending'
    and cv_path like auth.uid()::text || '/%'
    and not exists(select 1 from public.moderator_applications a where a.user_id = auth.uid() and a.status = 'pending')
  );

create policy consents_select on public.consents for select to authenticated
  using (user_id = auth.uid() or public.is_mod());

create policy contents_select on public.contents for select to authenticated
  using (author_id = auth.uid() or public.is_mod() or (status = 'onaylı' and public.is_active()));
create policy contents_insert on public.contents for insert to authenticated
  with check (author_id = auth.uid() and status = 'bekliyor' and public.is_creator() and author_display_name is null);
create policy contents_mod_update on public.contents for update to authenticated
  using (public.is_mod()) with check (public.is_mod());
create policy contents_mod_delete on public.contents for delete to authenticated
  using (public.is_mod());

create policy attempts_select on public.attempts for select to authenticated
  using (user_id = auth.uid() or public.is_mod());
create policy attempts_insert on public.attempts for insert to authenticated
  with check (
    user_id = auth.uid() and public.is_active()
    and exists(select 1 from public.contents c where c.id = content_id and c.status = 'onaylı' and c.author_id <> auth.uid())
  );
alter table public.learning_completions enable row level security;
create policy learning_completions_select on public.learning_completions for select to authenticated
  using (user_id = auth.uid());

create policy reviews_select on public.reviews for select to authenticated
  using (user_id = auth.uid() or public.is_mod());
create policy reviews_insert on public.reviews for insert to authenticated
  with check (
    user_id = auth.uid()
    and exists(select 1 from public.attempts a where a.user_id = auth.uid() and a.content_id = reviews.content_id)
    and exists(select 1 from public.contents c where c.id = content_id and c.status = 'onaylı' and c.author_id <> auth.uid())
  );

create function public.set_content_comment_author_nick() returns trigger
language plpgsql set search_path = public as $$
begin
  select nick into new.author_nick from public.profiles where id = new.author_id;
  if new.author_nick is null then raise exception 'yorum yazarı bulunamadı'; end if;
  return new;
end $$;
create trigger content_comment_author_nick
before insert on public.content_comments
for each row execute function public.set_content_comment_author_nick();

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
create policy content_comments_mod_update on public.content_comments for update to authenticated
  using (public.is_mod()) with check (public.is_mod());

create policy content_comment_reports_select on public.content_comment_reports for select to authenticated
  using (reporter_id = auth.uid() or public.is_mod());
create policy content_comment_reports_insert on public.content_comment_reports for insert to authenticated
  with check (
    reporter_id = auth.uid()
    and public.is_active()
    and exists(
      select 1 from public.content_comments c
      where c.id = comment_id and c.status = 'approved' and c.author_id <> auth.uid()
    )
  );
create policy content_comment_reports_mod_update on public.content_comment_reports for update to authenticated
  using (public.is_mod()) with check (public.is_mod());

create policy support_threads_select on public.support_threads for select to authenticated
  using (student_id = auth.uid() or public.is_mod());
create policy support_threads_insert on public.support_threads for insert to authenticated
  with check (student_id = auth.uid() and status = 'open' and public.is_active());
create policy support_threads_mod_update on public.support_threads for update to authenticated
  using (public.is_mod()) with check (public.is_mod());

create policy support_messages_select on public.support_messages for select to authenticated
  using (
    public.is_mod()
    or exists(
      select 1 from public.support_threads t
      where t.id = thread_id and t.student_id = auth.uid()
    )
  );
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

create policy social_posts_select on public.social_posts for select to authenticated
  using (
    author_id = auth.uid()
    or public.is_mod()
    or (
      status = 'published'
      and public.is_active()
      and public.is_approved_student(author_id)
      and not exists(
        select 1 from public.user_blocks b
        where (b.blocker_id = auth.uid() and b.blocked_id = author_id)
           or (b.blocker_id = author_id and b.blocked_id = auth.uid())
      )
    )
  );
create policy social_posts_insert on public.social_posts for insert to authenticated
  with check (author_id = auth.uid() and status = 'published' and public.is_approved_student(auth.uid()));
create policy social_posts_author_update on public.social_posts for update to authenticated
  using (author_id = auth.uid() and status = 'published')
  with check (author_id = auth.uid() and status = 'published');
create policy social_posts_mod_update on public.social_posts for update to authenticated
  using (public.is_mod()) with check (public.is_mod());
create policy social_posts_delete on public.social_posts for delete to authenticated
  using (author_id = auth.uid() or public.is_mod());

create policy social_replies_select on public.social_replies for select to authenticated
  using (
    author_id = auth.uid()
    or public.is_mod()
    or (
      status = 'published'
      and public.is_approved_student(auth.uid())
      and public.is_approved_student(author_id)
      and exists(select 1 from public.social_posts p where p.id = post_id and p.status = 'published')
      and not exists(
        select 1 from public.user_blocks b
        join public.social_posts p on p.id = social_replies.post_id
        where (b.blocker_id = auth.uid() and b.blocked_id in (author_id,p.author_id))
           or (b.blocker_id in (author_id,p.author_id) and b.blocked_id = auth.uid())
      )
    )
  );
create policy social_replies_insert on public.social_replies for insert to authenticated
  with check (
    author_id = auth.uid()
    and status = 'published'
    and public.is_approved_student(auth.uid())
    and exists(
      select 1 from public.social_posts p
      where p.id = post_id and p.status = 'published'
        and not exists(
          select 1 from public.user_blocks b
          where (b.blocker_id = auth.uid() and b.blocked_id = p.author_id)
             or (b.blocker_id = p.author_id and b.blocked_id = auth.uid())
        )
    )
  );
create policy social_replies_author_update on public.social_replies for update to authenticated
  using (author_id = auth.uid() and status = 'published')
  with check (author_id = auth.uid() and status = 'published');
create policy social_replies_mod_update on public.social_replies for update to authenticated
  using (public.is_mod()) with check (public.is_mod());
create policy social_replies_delete on public.social_replies for delete to authenticated
  using (author_id = auth.uid() or public.is_mod());

create policy social_reports_select on public.social_reports for select to authenticated
  using (reporter_id = auth.uid() or public.is_mod());
create policy social_reports_insert on public.social_reports for insert to authenticated
  with check (
    reporter_id = auth.uid()
    and public.is_approved_student(auth.uid())
    and (
      (post_id is not null and exists(
        select 1 from public.social_posts p
        where p.id = post_id and p.status = 'published' and p.author_id <> auth.uid()
      ))
      or
      (reply_id is not null and exists(
        select 1 from public.social_replies r
        join public.social_posts p on p.id = r.post_id
        where r.id = reply_id and r.status = 'published' and p.status = 'published'
          and r.author_id <> auth.uid()
      ))
    )
  );
create policy social_reports_mod_update on public.social_reports for update to authenticated
  using (public.is_mod()) with check (public.is_mod());

create policy dm_threads_select on public.dm_threads for select to authenticated
  using (participant_a = auth.uid() or participant_b = auth.uid());
create policy dm_messages_select on public.dm_messages for select to authenticated
  using (
    exists(
      select 1 from public.dm_threads t
      where t.id = thread_id and (t.participant_a = auth.uid() or t.participant_b = auth.uid())
    )
    or (
      public.is_mod()
      and exists(select 1 from public.dm_reports r where r.message_id = dm_messages.id)
    )
  );
create policy dm_messages_insert on public.dm_messages for insert to authenticated
  with check (
    sender_id = auth.uid()
    and public.is_approved_student(auth.uid())
    and exists(
      select 1 from public.dm_threads t
      where t.id = thread_id and t.status = 'accepted'
        and (t.participant_a = auth.uid() or t.participant_b = auth.uid())
        and not exists(
          select 1 from public.user_blocks b
          where (b.blocker_id = auth.uid() and b.blocked_id in (t.participant_a,t.participant_b))
             or (b.blocker_id in (t.participant_a,t.participant_b) and b.blocked_id = auth.uid())
        )
    )
  );

create policy user_blocks_select on public.user_blocks for select to authenticated
  using (blocker_id = auth.uid() or blocked_id = auth.uid());
create policy user_blocks_insert on public.user_blocks for insert to authenticated
  with check (
    blocker_id = auth.uid()
    and blocked_id <> auth.uid()
    and public.is_approved_student(auth.uid())
    and public.is_approved_student(blocked_id)
  );
create policy user_blocks_delete on public.user_blocks for delete to authenticated
  using (blocker_id = auth.uid());

create policy dm_reports_select on public.dm_reports for select to authenticated
  using (reporter_id = auth.uid() or public.is_mod());
create policy dm_reports_insert on public.dm_reports for insert to authenticated
  with check (
    reporter_id = auth.uid()
    and public.is_approved_student(auth.uid())
    and exists(
      select 1 from public.dm_messages m
      join public.dm_threads t on t.id = m.thread_id
      where m.id = message_id and m.sender_id <> auth.uid()
        and (t.participant_a = auth.uid() or t.participant_b = auth.uid())
    )
  );
create policy dm_reports_mod_update on public.dm_reports for update to authenticated
  using (public.is_mod()) with check (public.is_mod());

create function public.create_dm_request(p_recipient uuid, p_body text) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_sender uuid := auth.uid();
  v_a uuid;
  v_b uuid;
  v_thread uuid;
begin
  if v_sender is null or not public.is_approved_student(v_sender) then raise exception 'aktif öğrenci hesabı gerekli'; end if;
  if p_recipient is null or p_recipient = v_sender or not public.is_approved_student(p_recipient) then
    raise exception 'geçerli bir öğrenci profili seç';
  end if;
  if char_length(btrim(coalesce(p_body,''))) not between 1 and 1000 then raise exception 'ilk mesaj 1–1000 karakter olmalı'; end if;
  if exists(
    select 1 from public.user_blocks b
    where (b.blocker_id = v_sender and b.blocked_id = p_recipient)
       or (b.blocker_id = p_recipient and b.blocked_id = v_sender)
  ) then raise exception 'engellenen kullanıcıya istek gönderilemez'; end if;

  v_a := least(v_sender,p_recipient);
  v_b := greatest(v_sender,p_recipient);
  insert into public.dm_threads(participant_a,participant_b,requested_by,status)
  values(v_a,v_b,v_sender,'pending') returning id into v_thread;
  insert into public.dm_messages(thread_id,sender_id,body)
  values(v_thread,v_sender,btrim(p_body));
  return v_thread;
end $$;

create function public.respond_to_dm_request(p_thread uuid,p_status text) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_thread public.dm_threads;
  v_user uuid := auth.uid();
begin
  if v_user is null or not public.is_approved_student(v_user) then raise exception 'aktif öğrenci hesabı gerekli'; end if;
  if p_status is null or p_status not in ('accepted','rejected') then raise exception 'geçersiz istek durumu'; end if;
  select * into v_thread from public.dm_threads where id=p_thread for update;
  if v_thread.id is null or v_thread.status <> 'pending'
     or v_thread.requested_by = v_user
     or v_user not in (v_thread.participant_a,v_thread.participant_b) then
    raise exception 'bu sohbet isteği yanıtlanamıyor';
  end if;
  if not public.is_approved_student(v_thread.requested_by) then raise exception 'gönderen hesap etkin değil'; end if;
  if exists(
    select 1 from public.user_blocks b
    where (b.blocker_id = v_thread.participant_a and b.blocked_id = v_thread.participant_b)
       or (b.blocker_id = v_thread.participant_b and b.blocked_id = v_thread.participant_a)
  ) then raise exception 'engellenen kullanıcıyla sohbet açılamaz'; end if;
  update public.dm_threads set status=p_status where id=p_thread;
end $$;

-- ========== Görünümler ==========
-- İçerik + yazar takma adı + öğrenme istatistikleri. Görünüm sahibi (postgres) yetkisiyle çalışır,
-- bu yüzden görünürlük kuralı burada yazılıdır. Tekil deneme satırları istemciye asla açılmaz.
create view public.contents_feed as
select c.id, c.type, c.cat, c.title, c.summary, c.body, c.questions, c.status, c.created_at,
       c.author_id, coalesce(c.author_display_name, p.nick) as author_nick,
       coalesce(a.n_all, 0) as n_all, coalesce(a.n, 0) as n, coalesce(a.mean_g, 0) as mean_g,
       coalesce(r.m, 0) as m, coalesce(r.mean_r, 0) as mean_r,
       c.youtube_video_id, c.image_url, c.image_alt, c.image_credit,
       c.learning_outcome, c.framework_focus,
       c.learning_path_slug, c.learning_path_title, c.learning_path_summary,
       c.learning_path_level, c.learning_path_order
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

-- XP sunucuda hesaplanır, istemci değiştiremez: tamamlama 10, kazanç>0 için +5, değerlendirme 3.
create view public.my_xp as
select (select 10 * count(*) + 5 * count(*) filter (where post > pre) from public.attempts where user_id = auth.uid())
     + (select 3 * count(*) from public.reviews where user_id = auth.uid()) as xp;

create view public.community_profiles as
with attempt_by_content as (
  select c.id,c.author_id,count(a.user_id)::bigint as attempts,
    count(a.user_id) filter (where a.pre < 1)::bigint as n,
    coalesce(sum(greatest(-1,least(1,(a.post-a.pre)/nullif(1-a.pre,0)))::numeric) filter (where a.pre < 1),0::numeric) as gain_sum
  from public.contents c
  left join public.attempts a on a.content_id=c.id
  where c.status='onaylı'
  group by c.id,c.author_id
), review_by_content as (
  select c.id,count(r.user_id)::bigint as m,
    coalesce(sum((r.dogruluk+r.anlasilirlik+r.kaynak)/3.0),0) as rating_sum
  from public.contents c
  left join public.reviews r on r.content_id=c.id
  where c.status='onaylı'
  group by c.id
), creator_stats as (
  select a.author_id,count(*)::bigint as content_count,sum(a.attempts)::bigint as learning_attempts,
    sum(a.n)::bigint as n,sum(a.gain_sum) as gain_sum,sum(r.m)::bigint as m,sum(r.rating_sum) as rating_sum
  from attempt_by_content a
  join review_by_content r on r.id=a.id
  group by a.author_id
)
select p.id,p.nick,
  coalesce(
    (select 10*count(*)+5*count(*) filter (where a.post>a.pre) from public.attempts a where a.user_id=p.id)
    +(select 3*count(*) from public.reviews r where r.user_id=p.id),0
  )::int as xp,
  coalesce(cs.content_count,0)::int as content_count,
  coalesce(cs.learning_attempts,0)::int as learning_attempts,
  round(100*(
    0.7*greatest(0,least(1,(coalesce(cs.gain_sum,0)+8*0.3)/(coalesce(cs.n,0)+8)))
    +0.3*greatest(0,least(1,((coalesce(cs.rating_sum,0)+4*3)/(coalesce(cs.m,0)+4)-1)/4))
  ),1) as creator_score,
  (p.creator_status='aktif') as is_creator
from public.profiles p
left join creator_stats cs on cs.author_id=p.id
where p.role='ogrenci' and p.status='onaylı';

-- ========== İşlem fonksiyonları (RPC) ==========
create function public.apply_creator(p_veli_ad text, p_veli_iletisim text) returns void
language plpgsql security definer set search_path = public as $$
declare me profiles;
begin
  select * into me from profiles where id = auth.uid();
  if me.id is null or me.status <> 'onaylı' then raise exception 'hesap onaylı değil'; end if;
  if me.creator_status not in ('yok','reddedildi') then raise exception 'açık başvuru var'; end if;
  insert into consents(user_id, kind, note) values (me.id, 'aydinlatma', 'üretici başvurusu');
  insert into consents(user_id, kind, note) values (me.id, 'acik_riza', 'içeriklerin ve takma adın herkese açık gösterimi');
  if me.age < 18 then
    if coalesce(trim(p_veli_ad), '') = '' or coalesce(trim(p_veli_iletisim), '') = '' then
      raise exception 'veli bilgisi gerekli';
    end if;
    update profiles set creator_status = 'veli', veli_ad = trim(p_veli_ad), veli_iletisim = trim(p_veli_iletisim) where id = me.id;
    insert into consents(user_id, kind, note) values (me.id, 'veli_bildirimi', 'Veli onayı istendi: ' || trim(p_veli_ad));
  else
    update profiles set creator_status = 'incelemede' where id = me.id;
  end if;
end $$;

create function public.revoke_creator() returns void
language plpgsql security definer set search_path = public as $$
begin
  update profiles set creator_status = 'yok', veli_ad = null, veli_iletisim = null where id = auth.uid() and creator_status <> 'yok';
  update contents set status = 'bekliyor' where author_id = auth.uid() and status = 'onaylı';
  insert into consents(user_id, kind, note) values (auth.uid(), 'riza_geri_cekme', 'rıza geri çekildi, rütbe ve yayındaki içerikler kaldırıldı');
end $$;

create function public.mod_set_account(p_user uuid, p_status text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not is_mod() then raise exception 'yetkisiz'; end if;
  if p_status not in ('onaylı','reddedildi') then raise exception 'geçersiz durum'; end if;
  update profiles set status = p_status where id = p_user and role = 'ogrenci';
  insert into consents(user_id, kind, note) values (p_user, 'moderator_karari', 'Hesap ' || p_status);
end $$;

create function public.confirm_parent_consent(p_token_hash text) returns void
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

create function public.mod_set_creator(p_user uuid, p_status text) returns void
language plpgsql security definer set search_path = public as $$
declare cur text;
begin
  if not is_mod() then raise exception 'yetkisiz'; end if;
  select creator_status into cur from profiles where id = p_user and role = 'ogrenci';
  if not ((cur = 'veli' and p_status in ('incelemede','reddedildi')) or (cur = 'incelemede' and p_status in ('aktif','reddedildi'))) then
    raise exception 'geçersiz geçiş: % -> %', cur, p_status;
  end if;
  update profiles set creator_status = p_status where id = p_user;
  insert into consents(user_id, kind, note) values (p_user,
    case when cur = 'veli' and p_status = 'incelemede' then 'veli_onayi' else 'moderator_karari' end,
    case when cur = 'veli' and p_status = 'incelemede' then 'Veli onayı kaydedildi (imzalı form)'
         when p_status = 'aktif' then 'Rütbe onaylandı' else 'Başvuru reddedildi' end);
end $$;

create function public.mod_review_application(p_application uuid, p_status text) returns void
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

-- ========== Yetkiler ==========
revoke all on all tables in schema public from anon, authenticated;
revoke all on public.reserved_nicks from public, anon, authenticated;
grant select on public.profiles, public.consents, public.attempts, public.reviews to authenticated;
grant select, insert, update on public.content_comments, public.content_comment_reports to authenticated;
grant select, insert, update on public.support_threads to authenticated;
grant select, insert on public.support_messages to authenticated;
grant select, insert, update, delete on public.social_posts, public.social_replies to authenticated;
grant select, insert, update on public.social_reports to authenticated;
grant select on public.dm_threads to authenticated;
grant select, insert on public.dm_messages to authenticated;
grant select, insert, delete on public.user_blocks to authenticated;
grant select, insert, update on public.dm_reports to authenticated;
revoke all on public.community_profiles from public, anon, authenticated;
grant select on public.community_profiles to authenticated;
grant select, insert on public.moderator_applications to authenticated;
grant select, update on public.profiles to service_role;
grant select, insert, update on public.parent_consent_requests to service_role;
grant select, insert, update, delete on public.contents to authenticated;
grant insert on public.attempts, public.reviews to authenticated;
revoke all on public.learning_completions from public, anon, authenticated;
grant select on public.learning_completions to authenticated;
revoke execute on function public.record_learning_completion(uuid,double precision,double precision) from public, anon;
grant execute on function public.record_learning_completion(uuid,double precision,double precision) to authenticated;
grant select on public.contents_feed, public.my_xp to authenticated;

revoke execute on function public.apply_creator(text,text), public.revoke_creator(),
  public.mod_set_account(uuid,text), public.mod_set_creator(uuid,text) from public, anon;
grant execute on function public.apply_creator(text,text), public.revoke_creator(),
  public.mod_set_account(uuid,text), public.mod_set_creator(uuid,text) to authenticated;
revoke execute on function public.mod_review_application(uuid,text) from public, anon;
grant execute on function public.mod_review_application(uuid,text) to authenticated;
revoke execute on function public.confirm_parent_consent(text) from public, anon, authenticated;
grant execute on function public.confirm_parent_consent(text) to service_role;
grant execute on function public.nick_available(text), public.login_email_by_nick(text) to anon, authenticated;
revoke execute on function public.create_dm_request(uuid,text), public.respond_to_dm_request(uuid,text),
  public.is_approved_student(uuid) from public, anon;
grant execute on function public.create_dm_request(uuid,text), public.respond_to_dm_request(uuid,text),
  public.is_approved_student(uuid) to authenticated;

-- ========== Özel CV deposu ==========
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

create policy moderator_cv_insert_own on storage.objects for insert to authenticated
  with check (bucket_id = 'moderator-cvs' and (storage.foldername(name))[1] = auth.uid()::text);
create policy moderator_cv_select_owner_or_mod on storage.objects for select to authenticated
  using (
    bucket_id = 'moderator-cvs'
    and ((storage.foldername(name))[1] = auth.uid()::text or public.is_mod())
  );
create policy moderator_cv_delete_own on storage.objects for delete to authenticated
  using (bucket_id = 'moderator-cvs' and (storage.foldername(name))[1] = auth.uid()::text);

-- ========== İlk moderatör ==========
-- 1) Authentication > Users > Add user ile e-posta + parola ile bir kullanıcı oluşturun.
-- 2) Aşağıdaki satırı kendi e-postanızla çalıştırın:
--
 insert into public.profiles (id, nick, age, grade, role, status)
 select id, 'moderator1', 30, 'Diğer', 'moderator', 'onaylı' from auth.users where email = 'mehmeteminokumus23@gmail.com';
