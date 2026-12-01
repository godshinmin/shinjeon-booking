-- 보안 보완 ①: 입장 코드 무차별 대입(4자리 코드를 1만 번 찍어보기) 막기
-- 지금은 '코드 입력창'만 틀린 횟수를 세고, 예약·랭킹·작도 같은 다른 함수는 세지 않아서 그 함수들로 코드를 계속 찍어볼 수 있었어요.
-- 모든 함수의 코드 확인을 '틀린 횟수 세는 확인'으로 바꿔요. (같은 IP에서 10분에 30번 틀리면 잠깐 막힘)
create or replace function sj_private.gate_full(p text) returns boolean
language plpgsql security definer set search_path = pg_catalog, pg_temp as $$
declare ip text := sj_private.client_ip();
begin
  if coalesce(p, '') = '' then return false; end if;
  if sj_private.fail_count('entry', ip, 10) >= 30 then return false; end if;
  if sj_private.entry_ok(p) then return true; end if;
  if not sj_private.chal_code_ok(p) then perform sj_private.fail_add('entry', ip); end if;  -- 다른 종류의 올바른 코드는 실패로 세지 않음
  return false;
end $$;
create or replace function sj_private.gate_chal(p text) returns boolean
language plpgsql security definer set search_path = pg_catalog, pg_temp as $$
declare ip text := sj_private.client_ip();
begin
  if coalesce(p, '') = '' then return false; end if;
  if sj_private.fail_count('entry', ip, 10) >= 30 then return false; end if;
  if sj_private.chal_ok(p) then return true; end if;
  perform sj_private.fail_add('entry', ip);
  return false;
end $$;

do $$
declare r record; d text; n int := 0; skipped text := '';
begin
  for r in select p.oid, p.proname, p.provolatile from pg_proc p join pg_namespace s on s.oid = p.pronamespace
            where s.nspname = 'public' and p.prokind = 'f'
              and (p.prosrc like '%sj_private.entry_ok(p_entry)%' or p.prosrc like '%sj_private.chal_ok(p_entry)%')
              and p.proname not in ('sj_entry_check')
  loop
    if r.provolatile <> 'v' then skipped := skipped || r.proname || ' '; continue; end if;
    d := pg_get_functiondef(r.oid);
    d := replace(d, 'sj_private.entry_ok(p_entry)', 'sj_private.gate_full(p_entry)');
    d := replace(d, 'sj_private.chal_ok(p_entry)', 'sj_private.gate_chal(p_entry)');
    execute d; n := n + 1;
  end loop;
  raise notice '바꾼 함수 %개 / 건너뜀: %', n, skipped;
end $$;
notify pgrst, 'reload schema';
select 'OK 입장 코드 무차별 대입 방어 적용 (바꾼 함수 수는 아래 메시지 확인)' as result;
