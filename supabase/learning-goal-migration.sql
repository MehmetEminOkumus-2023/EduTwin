alter table public.contents
  add column if not exists learning_outcome text,
  add column if not exists framework_focus text;

alter table public.contents
  drop constraint if exists contents_learning_metadata_check;
alter table public.contents
  add constraint contents_learning_metadata_check check (
    (learning_outcome is null and framework_focus is null)
    or (
      learning_outcome is not null
      and char_length(btrim(learning_outcome)) between 10 and 240
      and framework_focus is not null
      and framework_focus in ('kavramsal_beceri','alan_becerisi','okuryazarlik','sosyal_duygusal','egilim','erdem_deger_eylem','belirtilmedi')
    )
  );

create or replace view public.contents_feed as
select c.id, c.type, c.cat, c.title, c.summary, c.body, c.questions, c.status, c.created_at,
       c.author_id, coalesce(c.author_display_name, p.nick) as author_nick,
       coalesce(a.n_all, 0) as n_all, coalesce(a.n, 0) as n, coalesce(a.mean_g, 0) as mean_g,
       coalesce(r.m, 0) as m, coalesce(r.mean_r, 0) as mean_r,
       c.youtube_video_id, c.image_url, c.image_alt, c.image_credit,
       c.learning_outcome, c.framework_focus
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
