-- 방문 통계 (ATTACK FC 앱)
-- Supabase SQL Editor에서 한 번 실행. 여러 번 실행해도 안전.
-- 개인정보 없음: 기기마다 앱이 만든 임의 ID(vid)만 저장.

create table if not exists public.app_visits (
  day  date not null default (now() at time zone 'Asia/Seoul')::date,
  vid  text not null,
  primary key (day, vid)
);
create table if not exists public.app_hits (
  day  date primary key,
  hits integer not null default 0
);
alter table public.app_visits enable row level security;   -- 정책 없음 = 직접 읽기/쓰기 불가 (함수로만)
alter table public.app_hits  enable row level security;

-- 앱이 열릴 때 호출: 방문 수 +1, 오늘 처음 온 기기면 방문자 +1. 집계를 돌려줌
create or replace function public.track_visit(p_vid text)
returns json language plpgsql security definer set search_path = public as $$
declare d date := (now() at time zone 'Asia/Seoul')::date;
begin
  if p_vid is null or length(p_vid) < 8 or length(p_vid) > 64 then
    raise exception 'bad vid';
  end if;
  insert into app_visits(day, vid) values (d, p_vid) on conflict do nothing;
  insert into app_hits(day, hits) values (d, 1) on conflict (day) do update set hits = app_hits.hits + 1;
  return json_build_object(
    'today_visitors', (select count(*) from app_visits where day = d),
    'total_visitors', (select count(*) from app_visits),
    'today_hits',     (select coalesce(hits,0) from app_hits where day = d),
    'total_hits',     (select coalesce(sum(hits),0) from app_hits));
end $$;

-- 관리자 화면용: 최근 N일 일별 집계
create or replace function public.visit_stats(p_days integer default 30)
returns table(day date, visitors bigint, hits integer) language sql security definer set search_path = public as $$
  select g.d::date, (select count(*) from app_visits v where v.day = g.d::date), coalesce((select h.hits from app_hits h where h.day = g.d::date), 0)
  from generate_series((now() at time zone 'Asia/Seoul')::date - (least(greatest(p_days,1),365) - 1), (now() at time zone 'Asia/Seoul')::date, interval '1 day') g(d)
  order by 1;
$$;

grant execute on function public.track_visit(text) to anon, authenticated;
grant execute on function public.visit_stats(integer) to anon, authenticated;
