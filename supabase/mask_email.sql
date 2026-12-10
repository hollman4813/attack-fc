-- members.kakao_nickname 에 들어간 이메일 가리기 (ATTACK FC 앱)
-- Supabase SQL Editor에서 한 번 실행. 여러 번 실행해도 안전.
-- 예: hollman4813@kakao.com → ho*********@kakao.com
-- (auth.users 의 카카오 계정 이메일은 Supabase 로그인에 쓰이므로 건드리지 않아요)

-- 1) 가리는 함수
create or replace function public.mask_email(v text)
returns text language sql immutable as $$
  select case
    when v is null or position('@' in v) = 0 then v
    else
      left(split_part(v,'@',1), case when length(split_part(v,'@',1)) <= 2 then 1 else 2 end)
      || repeat('*', greatest(2, length(split_part(v,'@',1)) - case when length(split_part(v,'@',1)) <= 2 then 1 else 2 end))
      || '@' || substr(v, position('@' in v) + 1)
  end
$$;

-- 2) 이미 저장된 이메일 가리기
update public.members
   set kakao_nickname = public.mask_email(kakao_nickname)
 where kakao_nickname like '%@%' and kakao_nickname not like '%*@%';

-- 3) 앞으로 새로 가입할 때도 가려서 저장
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.members (user_id, kakao_nickname)
  values (
    new.id,
    public.mask_email(coalesce(new.raw_user_meta_data->>'name',
             new.raw_user_meta_data->>'nickname',
             new.raw_user_meta_data->>'preferred_username',
             new.raw_user_meta_data->>'full_name'))
  )
  on conflict (user_id) do nothing;
  return new;
end $$;

-- 확인용: 남아 있는 이메일이 없으면 0
-- select count(*) from public.members where kakao_nickname like '%@%' and kakao_nickname not like '%*@%';
