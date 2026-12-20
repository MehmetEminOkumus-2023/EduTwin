alter table public.profiles add column if not exists email text;

update public.profiles p
set email=lower(u.email)
from auth.users u
where p.id=u.id and coalesce(p.email,'')='';

create unique index if not exists profiles_email_lower
on public.profiles (lower(email)) where email is not null;

create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.raw_user_meta_data ? 'nick' then
    if coalesce(new.raw_user_meta_data->>'aydinlatma','') <> 'true' then
      raise exception 'aydinlatma metni onayi gerekli';
    end if;
    insert into public.profiles(id, nick, email, age, grade)
    values (new.id, new.raw_user_meta_data->>'nick',
            lower(coalesce(new.email, '')),
            (new.raw_user_meta_data->>'age')::int,
            coalesce(new.raw_user_meta_data->>'grade', 'Diğer'));
    insert into public.consents(user_id, kind, note)
    values (new.id, 'aydinlatma', 'kayıt sırasında');
  end if;
  return new;
end;
$$;

create or replace function public.login_email_by_nick(p_nick text) returns text
language sql stable security definer set search_path = public as $$
  select lower(email) from public.profiles
  where lower(nick)=lower(p_nick) and email is not null
  limit 1
$$;

revoke execute on function public.login_email_by_nick(text) from public, anon;
grant execute on function public.login_email_by_nick(text) to anon, authenticated;
