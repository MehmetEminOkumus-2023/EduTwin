alter table public.profiles add column if not exists email text;

update public.profiles p
set email=lower(u.email)
from auth.users u
where p.id=u.id and coalesce(p.email,'')='';

create unique index if not exists profiles_email_lower
on public.profiles (lower(email)) where email is not null;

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
    insert into public.profiles(id, nick, email, age, grade)
    values (
      new.id,
      new.raw_user_meta_data->>'nick',
      lower(coalesce(new.email, '')),
      student_age,
      coalesce(new.raw_user_meta_data->>'grade', 'Diğer')
    );
    insert into public.consents(user_id, kind, note)
    values (new.id, 'aydinlatma', 'kayıt sırasında');
  end if;
  return new;
end;
$$;

create or replace function public.nick_available(p_nick text) returns boolean
language sql stable security definer set search_path = public as $$
  select not exists(select 1 from public.profiles where lower(nick) = lower(p_nick))
    and not exists(select 1 from public.reserved_nicks where lower(nick) = lower(p_nick))
$$;

create or replace function public.login_email_by_nick(p_nick text) returns text
language sql stable security definer set search_path = public as $$
  select lower(email) from public.profiles
  where lower(nick)=lower(p_nick) and email is not null
  limit 1
$$;

revoke execute on function public.login_email_by_nick(text) from public, anon;
grant execute on function public.login_email_by_nick(text) to anon, authenticated;
revoke execute on function public.nick_available(text) from public, anon;
grant execute on function public.nick_available(text) to anon, authenticated;
