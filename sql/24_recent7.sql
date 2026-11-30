-- 입장 화면 자습실 순위를 '이번 주(월요일 초기화)'가 아니라 '최근 7일(오늘 포함)'로
do $$
declare d text; n int := 0;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace s on s.oid = p.pronamespace
   where s.nspname = 'public' and p.proname = 'sj_public_board' limit 1;
  if d is null then raise exception 'sj_public_board 를 찾지 못했어요'; end if;
  if position('date_trunc(''week'', now() at time zone ''Asia/Seoul'')::date' in d) > 0 then
    d := replace(d, 'date_trunc(''week'', now() at time zone ''Asia/Seoul'')::date', '((now() at time zone ''Asia/Seoul'')::date - 6)'); n := n + 1;
  end if;
  if position('''week_end'', (v_ws + 6)::text' in d) > 0 then
    d := replace(d, '''week_end'', (v_ws + 6)::text', '''week_end'', v_today::text'); n := n + 1;
  end if;
  if n > 0 then execute d; raise notice '최근 7일 기준으로 바꿨어요 (% 곳)', n; else raise notice '이미 적용돼 있거나 찾을 위치가 없어요'; end if;
end $$;
notify pgrst, 'reload schema';
select 'OK 자습실 순위 최근 7일 기준 준비 완료' as result;
