-- 일정(경기 상세)의 쿼터별 골 기록은 누구나 입력할 수 있게
-- lineup_store 테이블 자체는 계속 관리자·운영진만 쓰기 가능하고,
-- 이 함수로만 'rec_경기ID_쿼터' 기록을 저장할 수 있음 (라인업·설정은 건드릴 수 없음)
-- 종료된 경기는 관리자·운영진만 수정 가능

create or replace function public.save_rec(p_match integer, p_q integer, p_data jsonb)
returns boolean
language plpgsql security definer
set search_path = public
as $$
declare st text; g jsonb;
begin
  if p_q is null or p_q not between 0 and 3 then raise exception 'bad quarter'; end if;
  select status into st from matches where id = p_match;
  if not found then raise exception 'no match'; end if;
  if st = 'finished' and coalesce(public.my_role(), '') not in ('admin','staff') then
    raise exception 'match finished';
  end if;

  g := coalesce(p_data->'goals', '[]'::jsonb);
  if jsonb_typeof(p_data) <> 'object' or jsonb_typeof(g) <> 'array'
     or jsonb_array_length(g) > 40
     or coalesce((p_data->>'them')::int, 0) not between 0 and 40
     or length(p_data::text) > 8000 then
    raise exception 'bad data';
  end if;

  insert into lineup_store(key, data, updated_at)
  values ('rec_' || p_match || '_' || p_q, p_data, now())
  on conflict (key) do update set data = excluded.data, updated_at = now();
  return true;
end $$;

revoke all on function public.save_rec(integer, integer, jsonb) from public;
grant execute on function public.save_rec(integer, integer, jsonb) to anon, authenticated;
