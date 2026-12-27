create table if not exists public.learning_completions (
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  content_id uuid not null references public.contents(id) on delete cascade,
  pre double precision not null check (pre between 0 and 1),
  post double precision not null check (post between 0 and 1),
  created_at timestamptz not null default now(),
  primary key (user_id, content_id)
);

insert into public.learning_completions(user_id, content_id, pre, post, created_at)
select user_id, content_id, pre, post, created_at
from public.attempts
on conflict (user_id, content_id) do nothing;

alter table public.learning_completions enable row level security;
drop policy if exists learning_completions_select on public.learning_completions;
create policy learning_completions_select on public.learning_completions for select to authenticated
  using (user_id = auth.uid());
revoke all on public.learning_completions from public, anon, authenticated;
grant select on public.learning_completions to authenticated;

create or replace function public.record_learning_completion(p_content_id uuid, p_pre double precision, p_post double precision)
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
revoke execute on function public.record_learning_completion(uuid,double precision,double precision) from public, anon;
grant execute on function public.record_learning_completion(uuid,double precision,double precision) to authenticated;
