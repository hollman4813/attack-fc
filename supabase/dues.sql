-- 회비 납부 내역 (ATTACK FC 앱)
-- Supabase SQL Editor에서 한 번 실행. 여러 번 실행해도 안전.
-- 본인은 자기 내역만, 관리자는 전체를 보고 기록할 수 있어요. (members.sql 의 my_role() 사용)

create table if not exists public.dues_payments (
  player_id   bigint  not null,
  period      text    not null check (period ~ '^[0-9]{4}-Q[1-4]$'),   -- 예: 2027-Q1
  due         integer not null default 0,        -- 낼 금액 (원)
  paid        boolean not null default false,
  paid_at     date,
  rest_months integer not null default 0,        -- 긴급 휴식 차감 개월
  memo        text,
  updated_by  uuid,
  updated_at  timestamptz not null default now(),
  primary key (player_id, period)
);
alter table public.dues_payments enable row level security;   -- 정책 없음: 아래 함수로만 읽고 씀

-- 내 회비 내역 (로그인한 회원 본인)
create or replace function public.dues_mine()
returns setof public.dues_payments language sql stable security definer set search_path = public as $$
  select d.* from public.dues_payments d
  join public.members m on m.player_id = d.player_id
  where m.user_id = auth.uid() and m.role in ('member','staff','admin')
  order by d.period
$$;

-- 관리자: 분기별 전체 내역
create or replace function public.dues_admin_list(p_period text)
returns setof public.dues_payments language plpgsql stable security definer set search_path = public as $$
begin
  if public.my_role() <> 'admin' then raise exception '관리자만 볼 수 있어요'; end if;
  return query select * from public.dues_payments where period = p_period;
end $$;

-- 관리자: 기록 저장 (없으면 추가, 있으면 수정)
create or replace function public.dues_admin_set(p_player bigint, p_period text, p_due integer, p_paid boolean,
                                                 p_paid_at date default null, p_rest integer default 0, p_memo text default null)
returns public.dues_payments language plpgsql security definer set search_path = public as $$
declare r public.dues_payments;
begin
  if public.my_role() <> 'admin' then raise exception '관리자만 기록할 수 있어요'; end if;
  insert into public.dues_payments(player_id, period, due, paid, paid_at, rest_months, memo, updated_by, updated_at)
  values (p_player, p_period, greatest(coalesce(p_due,0),0), coalesce(p_paid,false),
          case when coalesce(p_paid,false) then coalesce(p_paid_at, (now() at time zone 'Asia/Seoul')::date) end,
          greatest(coalesce(p_rest,0),0), nullif(btrim(coalesce(p_memo,'')),''), auth.uid(), now())
  on conflict (player_id, period) do update set
    due = excluded.due, paid = excluded.paid, paid_at = excluded.paid_at, rest_months = excluded.rest_months,
    memo = excluded.memo, updated_by = excluded.updated_by, updated_at = now()
  returning * into r;
  return r;
end $$;

revoke all on function public.dues_mine() from public, anon;
revoke all on function public.dues_admin_list(text) from public, anon;
revoke all on function public.dues_admin_set(bigint,text,integer,boolean,date,integer,text) from public, anon;
grant execute on function public.dues_mine() to authenticated;
grant execute on function public.dues_admin_list(text) to authenticated;
grant execute on function public.dues_admin_set(bigint,text,integer,boolean,date,integer,text) to authenticated;
