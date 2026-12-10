-- 보안: 읽기는 누구나, 저장·수정·삭제는 카카오로 로그인한 관리자·운영진만 (ATTACK FC 앱)
-- ⚠️ 앱 최신 버전이 배포된 뒤에 실행하세요. (이전 버전 앱은 저장할 때 로그인 토큰을 안 보내서 저장이 막혀요)
-- Supabase SQL Editor에서 한 번 실행. 여러 번 실행해도 안전. members.sql 의 my_role() 사용.

do $$
declare t text; p record;
begin
  foreach t in array array['players','matches','match_stats','match_votes','grounds','opponents','seasons','lineup_store'] loop
    if to_regclass('public.'||t) is null then continue; end if;   -- 없는 테이블은 건너뜀
    -- 기존 규칙(익명 쓰기 허용 등) 모두 지우고 새로 만듦
    for p in select policyname from pg_policies where schemaname='public' and tablename=t loop
      execute format('drop policy %I on public.%I', p.policyname, t);
    end loop;
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy %I on public.%I for select to anon, authenticated using (true)', t||'_read', t);
    execute format('create policy %I on public.%I for insert to authenticated with check (public.my_role() in (''admin'',''staff''))', t||'_ins', t);
    execute format('create policy %I on public.%I for update to authenticated using (public.my_role() in (''admin'',''staff'')) with check (public.my_role() in (''admin'',''staff''))', t||'_upd', t);
    execute format('create policy %I on public.%I for delete to authenticated using (public.my_role() in (''admin'',''staff''))', t||'_del', t);
    -- 익명 키로는 표 자체를 못 고치게 권한도 회수 (읽기만 남김)
    execute format('revoke insert, update, delete, truncate on public.%I from anon', t);
  end loop;
end $$;

-- 프로필 사진 저장소(profile): 보기는 그대로, 올리기·바꾸기·지우기는 관리자·운영진만
do $$
declare p record;
begin
  for p in select policyname from pg_policies
           where schemaname='storage' and tablename='objects'
             and (coalesce(qual,'') like '%profile%' or coalesce(with_check,'') like '%profile%') loop
    execute format('drop policy %I on storage.objects', p.policyname);
  end loop;
end $$;
create policy profile_read  on storage.objects for select to anon, authenticated using (bucket_id = 'profile');
create policy profile_ins   on storage.objects for insert to authenticated with check (bucket_id = 'profile' and public.my_role() in ('admin','staff'));
create policy profile_upd   on storage.objects for update to authenticated using (bucket_id = 'profile' and public.my_role() in ('admin','staff'));
create policy profile_del   on storage.objects for delete to authenticated using (bucket_id = 'profile' and public.my_role() in ('admin','staff'));

-- 확인: 표마다 규칙 4개(_read/_ins/_upd/_del)가 보이면 정상
-- select tablename, policyname, cmd, roles from pg_policies where schemaname='public' order by 1,2;
