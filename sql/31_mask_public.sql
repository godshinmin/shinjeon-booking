-- 보안 보완 ②: 입장 코드 없이는 실명이 안 내려가게 (지금은 서버가 실명을 그대로 주고 화면에서만 *로 가려요)
-- 코드를 안 넣고 호출하면 이름이 '황*완' 처럼 가려져서 나가요. 앱에서 코드를 넣고 들어오면 이전과 똑같이 실명이 보여요.
create or replace function sj_private.mask_star(s text) returns text
language sql immutable as $$
  select case when s is null or char_length(s) <= 1 then s
              when char_length(s) = 2 then left(s, 1) || '*'
              else left(s, 1) || repeat('*', char_length(s) - 2) || right(s, 1) end
$$;
-- 배열 안의 객체에 있는 name 값만 가려요 (챌린지 제목 같은 단독 name은 그대로)
create or replace function sj_private.mask_json(j jsonb, in_arr boolean default false) returns jsonb
language plpgsql immutable as $$
begin
  if j is null then return null; end if;
  if jsonb_typeof(j) = 'object' then
    return coalesce((select jsonb_object_agg(k,
        case when k = 'name' and in_arr and jsonb_typeof(v) = 'string' then to_jsonb(sj_private.mask_star(v #>> '{}'))
             when k = 'streaks' and jsonb_typeof(v) = 'object' then coalesce((select jsonb_object_agg(sj_private.mask_star(sk), sv) from jsonb_each(v) as s(sk, sv)), '{}'::jsonb)
             else sj_private.mask_json(v, false) end)
      from jsonb_each(j) as e(k, v)), '{}'::jsonb);
  elsif jsonb_typeof(j) = 'array' then
    return coalesce((select jsonb_agg(sj_private.mask_json(v, true)) from jsonb_array_elements(j) as e(v)), '[]'::jsonb);
  end if;
  return j;
end $$;

do $$
begin
  if to_regprocedure('sj_private.public_board_raw()') is null then
    if to_regprocedure('public.sj_public_board()') is null then raise exception 'sj_public_board 를 찾지 못했어요'; end if;
    alter function public.sj_public_board() set schema sj_private;
    alter function sj_private.sj_public_board() rename to public_board_raw;
  end if;
  if to_regprocedure('sj_private.public_chal_raw(integer)') is null then
    if to_regprocedure('public.sj_public_chal(integer)') is null then raise exception 'sj_public_chal 을 찾지 못했어요'; end if;
    alter function public.sj_public_chal(integer) set schema sj_private;
    alter function sj_private.sj_public_chal(integer) rename to public_chal_raw;
  end if;
end $$;
revoke all on function sj_private.public_board_raw() from public, anon, authenticated;
revoke all on function sj_private.public_chal_raw(integer) from public, anon, authenticated;

create or replace function public.sj_public_board(p_entry text default null) returns jsonb
language plpgsql security definer set search_path = pg_catalog, pg_temp as $$
declare r jsonb := sj_private.public_board_raw();
begin
  if sj_private.gate_chal(p_entry) then return r; end if;
  return sj_private.mask_json(r);
end $$;
create or replace function public.sj_public_chal(p_week int default null, p_entry text default null) returns jsonb
language plpgsql security definer set search_path = pg_catalog, pg_temp as $$
declare r jsonb := sj_private.public_chal_raw(p_week);
begin
  if sj_private.gate_chal(p_entry) then return r; end if;
  return sj_private.mask_json(r);
end $$;
revoke all on function public.sj_public_board(text) from public;
revoke all on function public.sj_public_chal(integer, text) from public;
grant execute on function public.sj_public_board(text) to anon, authenticated;
grant execute on function public.sj_public_chal(integer, text) to anon, authenticated;
notify pgrst, 'reload schema';
select 'OK 입장 전 실명 가림 적용' as result;
