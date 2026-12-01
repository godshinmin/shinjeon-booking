-- 보안 3단계: 수강생·설정 표 잠금 (새 대시보드가 배포되고 로그인·저장·삭제 테스트를 마친 뒤에만 실행!)
do $$
begin
  if to_regprocedure('public.sj_dash_login(text)') is null or to_regclass('sj_private.dash_admin') is null then raise exception '27번 SQL이 아직이에요. 중단합니다.'; end if;
  if (select count(*) from sj_private.dash_admin) = 0 then raise exception '대시보드 비밀번호가 비어 있어요. 중단합니다.'; end if;
end $$;
do $$
declare r record;
begin
  for r in select policyname, tablename from pg_policies where schemaname = 'public' and tablename in ('students', 'settings')
  loop execute format('drop policy %I on public.%I', r.policyname, r.tablename); end loop;
end $$;
alter table public.students enable row level security;
alter table public.settings enable row level security;
revoke all on public.students, public.settings from public, anon, authenticated;
delete from public.settings where key = 'teacher_password';
notify pgrst, 'reload schema';
select '잠금 완료 · 수강생 ' || (select count(*) from public.students) || '명 유지' as result;
-- 비상 롤백(옛 대시보드로 되돌릴 때만):
--   grant select, insert, update, delete on public.students, public.settings to anon;
--   create policy sj_anon_all on public.students for all to anon using (true) with check (true);
--   create policy sj_anon_all on public.settings for all to anon using (true) with check (true);
