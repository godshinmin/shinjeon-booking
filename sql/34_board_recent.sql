-- 작도 챌린지 탭(입장 후 화면)이 쓰는 sj_chal_board 에도 '최근 3주 인증일(recent)'을 붙여요. (33번은 입장 전 화면용)
do $$
begin
  if to_regprocedure('sj_private.chal_board_raw(text,integer)') is null then
    if to_regprocedure('public.sj_chal_board(text,integer)') is null then raise exception 'sj_chal_board 를 찾지 못했어요'; end if;
    alter function public.sj_chal_board(text, integer) set schema sj_private;
    alter function sj_private.sj_chal_board(text, integer) rename to chal_board_raw;
  end if;
end $$;
revoke all on function sj_private.chal_board_raw(text, integer) from public, anon, authenticated;

create or replace function public.sj_chal_board(p_entry text, p_week int default null) returns jsonb
language plpgsql security definer set search_path = pg_catalog, pg_temp as $$
declare r jsonb := sj_private.chal_board_raw(p_entry, p_week); v_today text; v_recent jsonb;
begin
  if coalesce(r->>'ok', '') <> 'true' then return r; end if;
  v_today := r->>'today';
  if v_today is not null then
    select coalesce(jsonb_agg(jsonb_build_object('name', t.name, 'ds', t.ds)), '[]'::jsonb) into v_recent
      from (select name, jsonb_agg(day order by day) as ds
              from (select distinct name, day from sj_private.chal_posts
                     where day >= ((v_today::date - 20))::text and day <= v_today) x
             group by name limit 200) t;
    r := r || jsonb_build_object('recent', v_recent);
  end if;
  return r;
end $$;
revoke all on function public.sj_chal_board(text, integer) from public;
grant execute on function public.sj_chal_board(text, integer) to anon, authenticated;
notify pgrst, 'reload schema';
select 'OK 챌린지 탭 최근 7일 칸 준비 완료' as result;
