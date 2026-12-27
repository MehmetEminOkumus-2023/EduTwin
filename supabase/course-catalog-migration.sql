alter table public.contents
  add column if not exists learning_path_slug text,
  add column if not exists learning_path_title text,
  add column if not exists learning_path_summary text,
  add column if not exists learning_path_level text,
  add column if not exists learning_path_order int;

alter table public.contents
  drop constraint if exists contents_learning_path_check;
alter table public.contents
  add constraint contents_learning_path_check check (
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
  );

create unique index if not exists contents_learning_path_order_unique
  on public.contents(learning_path_slug, learning_path_order) where learning_path_slug is not null;

create or replace view public.contents_feed as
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
