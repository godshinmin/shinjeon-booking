-- 임시 폐쇄: 대시보드(수강생·설정)와 학습 트래커(user_data·shared_data) 표를 외부에서 못 열게 닫아요.
-- 자습실 예약·작도 챌린지 앱은 함수(RPC)로만 쓰기 때문에 영향이 없어요. 데이터는 지우지 않아요.
-- 26번 SQL(자습실 표 잠금)과는 별개예요. 둘 다 실행하세요.
create table if not exists public.bak_20261201_students as select * from public.students;
create table if not exists public.bak_20261201_settings as select * from public.settings;
alter table public.bak_20261201_students enable row level security;
alter table public.bak_20261201_settings enable row level security;
revoke all on public.bak_20261201_students, public.bak_20261201_settings from public, anon, authenticated;

do $$
declare r record; t text;
begin
  foreach t in array array['students', 'settings', 'user_data', 'shared_data', 'admins'] loop
    if to_regclass('public.' || t) is not null then
      for r in select policyname from pg_policies where schemaname = 'public' and tablename = t loop
        execute format('drop policy %I on public.%I', r.policyname, t);
      end loop;
      execute format('alter table public.%I enable row level security', t);
      execute format('revoke all on public.%I from public, anon, authenticated', t);
    end if;
  end loop;
end $$;
notify pgrst, 'reload schema';
select '폐쇄 완료 · 수강생 ' || (select count(*) from public.students) || '명 데이터는 그대로 유지' as result;

-- 다시 열 때(나중에 Claude에게 요청): 대시보드는 27번 SQL을 실행하면 서버 로그인 방식으로 안전하게 열려요.
-- 학습 트래커 비상 복구(예전 정책 그대로 되살리려면 supabase/schema.sql 의 정책 부분을 다시 실행):
--   grant select, insert, update, delete on public.user_data, public.shared_data to authenticated;
