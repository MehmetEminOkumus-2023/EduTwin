do $$
begin
  if to_regclass('public.attempts') is null
     or to_regclass('public.reviews') is null
     or to_regclass('public.contents') is null
     or not exists (
       select 1 from information_schema.columns
       where table_schema = 'public' and table_name = 'attempts' and column_name = 'form_order'
     ) then
    raise exception 'pilot-data-migration requires server-scoring-migration';
  end if;
end $$;

create table if not exists public.pilot_participant_codes (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  anonymous_code text not null unique
    default upper(substr(replace(gen_random_uuid()::text,'-',''),1,16))
    check (anonymous_code ~ '^[A-F0-9]{16}$'),
  created_at timestamptz not null default now()
);
alter table public.pilot_participant_codes enable row level security;
revoke all on public.pilot_participant_codes from public, anon, authenticated;

create table if not exists public.sus_responses (
  id uuid primary key default gen_random_uuid(),
  anonymous_code text not null references public.pilot_participant_codes(anonymous_code) on delete cascade,
  item_1 smallint not null check (item_1 between 1 and 5),
  item_2 smallint not null check (item_2 between 1 and 5),
  item_3 smallint not null check (item_3 between 1 and 5),
  item_4 smallint not null check (item_4 between 1 and 5),
  item_5 smallint not null check (item_5 between 1 and 5),
  item_6 smallint not null check (item_6 between 1 and 5),
  item_7 smallint not null check (item_7 between 1 and 5),
  item_8 smallint not null check (item_8 between 1 and 5),
  item_9 smallint not null check (item_9 between 1 and 5),
  item_10 smallint not null check (item_10 between 1 and 5),
  created_at timestamptz not null default now()
);
create index if not exists sus_responses_created_at_idx
  on public.sus_responses(created_at desc);
alter table public.sus_responses enable row level security;
drop policy if exists sus_responses_mod_select on public.sus_responses;
create policy sus_responses_mod_select on public.sus_responses
  for select to authenticated using (public.is_mod());
drop policy if exists sus_responses_mod_insert on public.sus_responses;
create policy sus_responses_mod_insert on public.sus_responses
  for insert to authenticated with check (public.is_mod());
revoke all on public.sus_responses from public, anon, authenticated;
grant select, insert on public.sus_responses to authenticated;

create or replace function public.export_pilot_data()
returns table (
  anonymous_code text,
  content_code text,
  form_order text,
  pre_score double precision,
  post_score double precision,
  hake_gain double precision,
  review_score numeric,
  recorded_at timestamptz
)
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or not exists (
    select 1 from public.profiles
    where id = auth.uid() and role = 'moderator' and status = 'onaylı'
  ) then
    raise exception 'onaylı moderatör oturumu gerekli';
  end if;

  insert into public.pilot_participant_codes(user_id)
  select distinct a.user_id
  from public.attempts a
  on conflict (user_id) do nothing;

  return query
  select pc.anonymous_code,
         upper(substr(replace(c.id::text,'-',''),1,16)) as content_code,
         coalesce(a.form_order,'legacy') as form_order,
         a.pre as pre_score,
         a.post as post_score,
         case when a.pre < 1
           then greatest(-1,least(1,(a.post-a.pre)/nullif(1-a.pre,0)))
           else null
         end as hake_gain,
         case when r.content_id is null then null
           else (r.dogrukluk+r.anlasilirlik+r.kaynak)::numeric/3
         end as review_score,
         a.created_at as recorded_at
  from public.attempts a
  join public.pilot_participant_codes pc on pc.user_id = a.user_id
  join public.contents c on c.id = a.content_id
  left join public.reviews r on r.user_id = a.user_id and r.content_id = a.content_id
  order by a.created_at, pc.anonymous_code, c.id;
end $$;

revoke execute on function public.export_pilot_data() from public, anon;
grant execute on function public.export_pilot_data() to authenticated;
