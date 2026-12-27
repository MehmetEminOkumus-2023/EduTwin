alter table public.contents
  add column if not exists forms_equivalent boolean not null default false;

create or replace function public.require_equivalent_parallel_forms()
returns trigger language plpgsql set search_path = public as $$
declare
  v_parallel boolean;
  v_form_a_count int;
  v_form_b_count int;
begin
  if new.status <> 'onaylı' then return new; end if;

  select exists (
    select 1 from jsonb_array_elements(new.questions) q(value)
    where q.value ? 'form' or q.value ? 'pair'
  ) into v_parallel;
  if not v_parallel then return new; end if;
  if new.forms_equivalent is not true then
    raise exception 'Parallel forms need moderator equivalence approval';
  end if;
  if exists (
    select 1 from jsonb_array_elements(new.questions) q(value)
    where coalesce(q.value->>'form' not in ('A','B'),true)
       or jsonb_typeof(q.value->'pair') is distinct from 'number'
       or (q.value->>'pair') !~ '^[1-9][0-9]*$'
  ) then
    raise exception 'Parallel questions require a valid form and pair';
  end if;

  select count(*) filter (where q.value->>'form' = 'A'),
         count(*) filter (where q.value->>'form' = 'B')
  into v_form_a_count, v_form_b_count
  from jsonb_array_elements(new.questions) q(value);
  if v_form_a_count < 5 or v_form_b_count < 5 or v_form_a_count <> v_form_b_count then
    raise exception 'Each parallel form must contain at least five questions';
  end if;
  if exists (
    select q.value->>'pair'
    from jsonb_array_elements(new.questions) q(value)
    group by q.value->>'pair'
    having count(*) <> 2
       or count(*) filter (where q.value->>'form' = 'A') <> 1
       or count(*) filter (where q.value->>'form' = 'B') <> 1
  ) then
    raise exception 'Each question pair must contain one A and one B item';
  end if;
  return new;
end $$;

drop trigger if exists contents_require_parallel_forms_on_insert on public.contents;
create trigger contents_require_parallel_forms_on_insert
  before insert on public.contents
  for each row execute function public.require_equivalent_parallel_forms();
drop trigger if exists contents_require_parallel_forms_on_update on public.contents;
create trigger contents_require_parallel_forms_on_update
  before update of status, questions, forms_equivalent on public.contents
  for each row execute function public.require_equivalent_parallel_forms();

create or replace view public.contents_feed as
select c.id, c.type, c.cat, c.title, c.summary, c.body, c.questions, c.status, c.created_at,
       c.author_id, coalesce(c.author_display_name, p.nick) as author_nick,
       coalesce(a.n_all, 0) as n_all, coalesce(a.n, 0) as n, coalesce(a.mean_g, 0) as mean_g,
       coalesce(r.m, 0) as m, coalesce(r.mean_r, 0) as mean_r,
       c.youtube_video_id, c.image_url, c.image_alt, c.image_credit,
       c.learning_outcome, c.framework_focus,
       c.learning_path_slug, c.learning_path_title, c.learning_path_summary,
       c.learning_path_level, c.learning_path_order,
       c.forms_equivalent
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
