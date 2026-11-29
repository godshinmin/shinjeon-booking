-- 입장 화면의 자습실 순위를 5명 → 20명까지 (작도 챌린지는 이미 30명까지 내려줘요)
do $$
declare d text;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace s on s.oid = p.pronamespace
   where s.nspname = 'public' and p.proname = 'sj_public_board' limit 1;
  if d is null then raise exception 'sj_public_board 를 찾지 못했어요'; end if;
  if position('order by 2 desc, 1 limit 5) t' in d) > 0 then
    execute replace(d, 'order by 2 desc, 1 limit 5) t', 'order by 2 desc, 1 limit 20) t');
    raise notice '자습실 순위 20명으로 변경했어요';
  else
    raise notice '이미 적용돼 있거나 찾을 위치가 없어요';
  end if;
end $$;
notify pgrst, 'reload schema';
select 'OK 입장 화면 자습실 순위 20명 준비 완료' as result;
