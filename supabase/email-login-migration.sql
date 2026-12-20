alter table public.profiles add column if not exists email text;

update public.profiles p
set email=lower(u.email)
from auth.users u
where p.id=u.id and coalesce(p.email,'')='';

create unique index if not exists profiles_email_lower
on public.profiles (lower(email)) where email is not null;

create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  student_age int;
  guardian text;
  has_parent_consent boolean;
begin
  if new.raw_user_meta_data ? 'nick' then
    if coalesce(new.raw_user_meta_data->>'aydinlatma','') <> 'true' then
      raise exception 'aydinlatma metni onayi gerekli';
    end if;
    student_age := (new.raw_user_meta_data->>'age')::int;
    if student_age < 15 then raise exception '15 yaş altı kayıt olamaz'; end if;

    select count(*) = 2 into has_parent_consent
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'profiles'
      and column_name in ('guardian_email','parent_consent_status');

    if has_parent_consent then
      guardian := lower(trim(coalesce(new.raw_user_meta_data->>'guardian_email','')));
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
    else
      insert into public.profiles(id, nick, email, age, grade)
      values (
        new.id,
        new.raw_user_meta_data->>'nick',
        lower(coalesce(new.email, '')),
        student_age,
        coalesce(new.raw_user_meta_data->>'grade', 'Diğer')
      );
    end if;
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
