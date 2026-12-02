-- 작도 챌린지 2주차부터: 요일 칸이 '이번 주'가 아니라 '최근 7일'로 하루씩 밀리도록, 최근 3주 인증일을 함께 내려줘요.
-- (31번에서 만든 sj_public_chal 안내를 그대로 두고 'recent' 항목만 추가해요. 이름은 코드 없이는 가려져요)
create or replace function public.sj_public_chal(p_week int default null, p_entry text default null) returns jsonb
language plpgsql security definer set search_path = pg_catalog, pg_temp as $$
declare r jsonb := sj_private.public_chal_raw(p_week); v_today text := r->>'today'; v_recent jsonb;
begin
  if v_today is not null then
    select coalesce(jsonb_agg(jsonb_build_object('name', t.name, 'ds', t.ds)), '[]'::jsonb) into v_recent
      from (select name, jsonb_agg(day order by day) as ds
              from (select distinct name, day from sj_private.chal_posts
                     where day >= ((v_today::date - 20))::text and day <= v_today) x
             group by name limit 200) t;
    r := r || jsonb_build_object('recent', v_recent);
  end if;
  if sj_private.gate_chal(p_entry) then return r; end if;
  return sj_private.mask_json(r);
end $$;
notify pgrst, 'reload schema';
select 'OK 최근 7일 칸 준비 완료' as result;
