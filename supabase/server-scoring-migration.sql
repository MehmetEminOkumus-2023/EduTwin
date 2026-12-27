do $$
begin
  if to_regclass('public.contents') is null
     or to_regclass('public.attempts') is null
     or to_regclass('public.learning_completions') is null
     or to_regclass('public.profiles') is null then
    raise exception 'server-scoring-migration requires the base EduTwin schema';
  end if;
end $$;

alter table public.attempts
  add column if not exists form_order text not null default 'legacy';
alter table public.attempts
  drop constraint if exists attempts_form_order_check;
alter table public.attempts
  add constraint attempts_form_order_check
  check (form_order in ('A>B','B>A','legacy'));
revoke insert, update, delete on public.attempts from public, anon, authenticated;

create table if not exists public.content_answer_keys (
  content_id uuid primary key references public.contents(id) on delete cascade,
  answer_key jsonb not null check (
    jsonb_typeof(answer_key) = 'array'
    and jsonb_array_length(answer_key) >= 1
  ),
  created_at timestamptz not null default now()
);
alter table public.content_answer_keys enable row level security;
drop policy if exists content_answer_keys_select on public.content_answer_keys;
create policy content_answer_keys_select on public.content_answer_keys
  for select to authenticated
  using (
    public.is_mod()
    or exists (
      select 1 from public.contents c
      where c.id = content_id and c.author_id = auth.uid()
    )
  );
revoke all on public.content_answer_keys from public, anon, authenticated;
grant select on public.content_answer_keys to authenticated;

create table if not exists public.test_sessions (
  user_id uuid not null references public.profiles(id) on delete cascade,
  content_id uuid not null references public.contents(id) on delete cascade,
  pre_score double precision not null check (pre_score between 0 and 1),
  form_order text not null check (form_order in ('A>B','B>A')),
  created_at timestamptz not null default now(),
  primary key (user_id, content_id)
);
alter table public.test_sessions enable row level security;
revoke all on public.test_sessions from public, anon, authenticated;

do $$
begin
  if exists (
    select 1
    from public.contents c
    where not exists (
      select 1 from public.content_answer_keys k where k.content_id = c.id
    )
    and (
      jsonb_typeof(c.questions) <> 'array'
      or exists (
        select 1
        from jsonb_array_elements(
          case when jsonb_typeof(c.questions) = 'array' then c.questions else '[]'::jsonb end
        ) q(value)
        where jsonb_typeof(q.value->'a') is distinct from 'number'
           or q.value->>'a' not in ('0','1','2')
      )
    )
  ) then
    raise exception 'Existing contents contain questions without a valid answer key';
  end if;
end $$;

insert into public.content_answer_keys(content_id, answer_key)
select c.id, jsonb_agg((q.value->>'a')::int order by q.ordinality)
from public.contents c
cross join lateral jsonb_array_elements(
  case when jsonb_typeof(c.questions) = 'array' then c.questions else '[]'::jsonb end
) with ordinality q(value, ordinality)
where not exists (
  select 1 from public.content_answer_keys k where k.content_id = c.id
)
group by c.id
having bool_and(jsonb_typeof(q.value->'a') = 'number' and q.value->>'a' in ('0','1','2'));

update public.contents c
set questions = (
  select jsonb_agg(q.value - 'a' order by q.ordinality)
  from jsonb_array_elements(c.questions) with ordinality q(value, ordinality)
)
where jsonb_typeof(c.questions) = 'array'
  and exists (
    select 1 from jsonb_array_elements(c.questions) q(value) where q.value ? 'a'
  );

create or replace function public.capture_content_answer_key()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_answers jsonb;
begin
  if pg_trigger_depth() > 1 then return new; end if;
  if jsonb_typeof(new.questions) <> 'array' then
    raise exception 'questions must be a JSON array';
  end if;
  if not exists (
    select 1 from jsonb_array_elements(new.questions) q(value) where q.value ? 'a'
  ) then
    raise exception 'Each new question must include an answer key';
  end if;
  if exists (
    select 1
    from jsonb_array_elements(new.questions) q(value)
    where jsonb_typeof(q.value->'a') is distinct from 'number'
       or q.value->>'a' not in ('0','1','2')
  ) then
    raise exception 'Question answer keys must be option indexes from 0 to 2';
  end if;

  select jsonb_agg((q.value->>'a')::int order by q.ordinality)
  into v_answers
  from jsonb_array_elements(new.questions) with ordinality q(value, ordinality);

  insert into public.content_answer_keys(content_id, answer_key)
  values (new.id, v_answers)
  on conflict (content_id) do update set answer_key = excluded.answer_key;

  update public.contents c
  set questions = (
    select jsonb_agg(q.value - 'a' order by q.ordinality)
    from jsonb_array_elements(c.questions) with ordinality q(value, ordinality)
  )
  where c.id = new.id;
  return new;
end $$;

drop trigger if exists contents_capture_answer_key_insert on public.contents;
create trigger contents_capture_answer_key_insert
  after insert on public.contents
  for each row execute function public.capture_content_answer_key();
drop trigger if exists contents_capture_answer_key_update on public.contents;
create trigger contents_capture_answer_key_update
  after update of questions on public.contents
  for each row execute function public.capture_content_answer_key();

create or replace function public.get_test_form(p_content_id uuid, p_phase text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_content public.contents%rowtype;
  v_order text;
  v_form text;
  v_parallel boolean;
  v_questions jsonb;
begin
  if p_phase is null or p_phase not in ('pre','post') then raise exception 'phase must be pre or post'; end if;
  if auth.uid() is null or not exists (
    select 1 from public.profiles
    where id = auth.uid() and role = 'ogrenci' and status = 'onaylı'
  ) then
    raise exception 'onaylı öğrenci oturumu gerekli';
  end if;

  select c.* into v_content
  from public.contents c
  where c.id = p_content_id
    and (c.status = 'onaylı' or c.author_id = auth.uid());
  if not found then raise exception 'eğitim bulunamadı'; end if;
  if exists (
    select 1 from public.attempts a
    where a.user_id = auth.uid() and a.content_id = p_content_id
  ) or exists (
    select 1 from public.learning_completions lc
    where lc.user_id = auth.uid() and lc.content_id = p_content_id
  ) then
    raise exception 'Bu eğitim için ilk deneme tamamlandı';
  end if;

  select exists (
    select 1 from jsonb_array_elements(v_content.questions) q(value)
    where q.value ? 'form' or q.value ? 'pair'
  ) into v_parallel;

  if v_parallel and exists (
    select 1 from jsonb_array_elements(v_content.questions) q(value)
    where coalesce(q.value->>'form' not in ('A','B'),true)
       or jsonb_typeof(q.value->'pair') is distinct from 'number'
       or (q.value->>'pair') !~ '^[1-9][0-9]*$'
  ) then
    raise exception 'Parallel questions require a valid form and pair';
  end if;
  if v_parallel and exists (
    select q.value->>'pair'
    from jsonb_array_elements(v_content.questions) q(value)
    group by q.value->>'pair'
    having count(*) <> 2
       or count(*) filter (where q.value->>'form' = 'A') <> 1
       or count(*) filter (where q.value->>'form' = 'B') <> 1
  ) then
    raise exception 'Each question pair must contain one A and one B item';
  end if;

  if p_phase = 'pre' then
    v_order := case
      when mod(get_byte(decode(substr(md5(auth.uid()::text || ':' || p_content_id::text),1,2),'hex'),0),2) = 0
        then 'A>B'
      else 'B>A'
    end;
  else
    select ts.form_order into v_order
    from public.test_sessions ts
    where ts.user_id = auth.uid() and ts.content_id = p_content_id;
    if not found then raise exception 'Ön test oturumu bulunamadı'; end if;
  end if;
  v_form := case when p_phase = 'pre' then split_part(v_order,'>',1) else split_part(v_order,'>',2) end;

  select jsonb_agg(
    (q.value - 'a') || jsonb_build_object('question_index',q.ordinality - 1)
    order by case when v_parallel then (q.value->>'pair')::int else q.ordinality end
  ) into v_questions
  from jsonb_array_elements(v_content.questions) with ordinality q(value, ordinality)
  where (v_parallel and q.value->>'form' = v_form)
     or (not v_parallel and mod(q.ordinality - 1,2) =
       case when v_form = 'A' then 0 else 1 end);

  if v_questions is null or jsonb_array_length(v_questions) < 1 then
    raise exception 'No questions available for assigned form';
  end if;
  return jsonb_build_object(
    'form',v_form,
    'legacy',not v_parallel,
    'questions',v_questions
  );
end $$;

create or replace function public.submit_test(p_content_id uuid, p_phase text, p_answers int[])
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_form jsonb;
  v_answer_key jsonb;
  v_session public.test_sessions%rowtype;
  v_content public.contents%rowtype;
  v_question jsonb;
  v_index int;
  v_expected int;
  v_position bigint;
  v_count int;
  v_correct_count int := 0;
  v_correct boolean;
  v_correctness jsonb := '[]'::jsonb;
  v_score double precision;
  v_counted boolean := false;
begin
  if p_phase is null or p_phase not in ('pre','post') then raise exception 'phase must be pre or post'; end if;
  v_form := public.get_test_form(p_content_id,p_phase);
  v_count := jsonb_array_length(v_form->'questions');
  if p_answers is null or cardinality(p_answers) <> v_count
     or array_lower(p_answers,1) <> 1
     or exists (select 1 from unnest(p_answers) answer where answer is null or answer not between 0 and 2) then
    raise exception 'Answers must contain one option index per question';
  end if;

  select k.answer_key into v_answer_key
  from public.content_answer_keys k where k.content_id = p_content_id;
  if not found or jsonb_array_length(v_answer_key) <> jsonb_array_length(
    (select c.questions from public.contents c where c.id = p_content_id)
  ) then
    raise exception 'Answer key is unavailable';
  end if;

  for v_question, v_position in
    select q.value, q.ordinality
    from jsonb_array_elements(v_form->'questions') with ordinality q(value, ordinality)
  loop
    v_index := (v_question->>'question_index')::int;
    v_expected := (v_answer_key->>v_index)::int;
    v_correct := p_answers[v_position::int] = v_expected;
    if v_correct then v_correct_count := v_correct_count + 1; end if;
    v_correctness := v_correctness || jsonb_build_array(v_correct);
  end loop;
  v_score := v_correct_count::double precision / v_count;

  if p_phase = 'pre' then
    insert into public.test_sessions(user_id,content_id,pre_score,form_order)
    values (auth.uid(),p_content_id,v_score,
      case when v_form->>'form' = 'A' then 'A>B' else 'B>A' end)
    on conflict (user_id,content_id) do nothing;
    select ts.* into v_session from public.test_sessions ts
    where ts.user_id = auth.uid() and ts.content_id = p_content_id;
    return jsonb_build_object('score',v_session.pre_score,'form_order',v_session.form_order);
  end if;

  select ts.* into v_session
  from public.test_sessions ts
  where ts.user_id = auth.uid() and ts.content_id = p_content_id
  for update;
  if not found then raise exception 'Ön test oturumu bulunamadı'; end if;
  select c.* into v_content from public.contents c where c.id = p_content_id;
  if not found then raise exception 'eğitim bulunamadı'; end if;

  if v_content.status = 'onaylı' then
    insert into public.learning_completions(user_id,content_id,pre,post)
    values (auth.uid(),p_content_id,v_session.pre_score,v_score)
    on conflict (user_id,content_id) do nothing;
    if v_content.author_id <> auth.uid() then
      insert into public.attempts(user_id,content_id,pre,post,form_order)
      values (auth.uid(),p_content_id,v_session.pre_score,v_score,v_session.form_order)
      on conflict (user_id,content_id) do nothing;
      v_counted := found;
    end if;
  end if;
  delete from public.test_sessions
  where user_id = auth.uid() and content_id = p_content_id;

  return jsonb_build_object(
    'score',v_score,
    'pre_score',v_session.pre_score,
    'correctness',v_correctness,
    'counted',v_counted,
    'form_order',v_session.form_order
  );
end $$;

revoke execute on function public.record_learning_completion(uuid,double precision,double precision)
  from public, anon, authenticated;
revoke execute on function public.get_test_form(uuid,text) from public, anon;
grant execute on function public.get_test_form(uuid,text) to authenticated;
revoke execute on function public.submit_test(uuid,text,int[]) from public, anon;
grant execute on function public.submit_test(uuid,text,int[]) to authenticated;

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
