-- 홈페이지용 반(선생님)별 순위: 선생님 이름과 순위만 내려줘요. 학생 이름·시간·인원 같은 세부 내용은 안 내려가요.
-- 계산은 앱의 반별 대항전과 같아요: 반 전체 합계 ÷ 반 인원 (1인 평균), 동점이면 같은 순위.
create or replace function public.sj_public_teacher_rank() returns jsonb
language plpgsql security definer set search_path = pg_catalog, pg_temp as $$
declare
  v_today date := (now() at time zone 'Asia/Seoul')::date;
  v_cfg jsonb := sj_private.cfg_latest();
  v_show boolean := coalesce((v_cfg->>'showRanking')::boolean, true);
  v_since text := coalesce(nullif(v_cfg->>'rankingSince', ''), '2000-01-01');
  v_from text; v_nowm int; v_list jsonb; v_chal jsonb; v_study jsonb;
begin
  v_from := greatest((v_today - 6)::text, v_since);
  v_nowm := extract(hour from (now() at time zone 'Asia/Seoul'))::int * 60 + extract(minute from (now() at time zone 'Asia/Seoul'))::int;
  select list into v_list from sj_private.chal_teachers where id = 1;

  -- ✍️ 작도: 인증한 날(중복 제외) 합계 ÷ 인원
  select coalesce(jsonb_agg(jsonb_build_object('t', t, 'rank', rk) order by rk, t), '[]'::jsonb) into v_chal
    from (select t, rank() over (order by avg_v desc) as rk
            from (select m.teacher as t, sum(coalesce(d.n, 0))::numeric / count(*) as avg_v
                    from sj_private.chal_member m
                    left join (select sj_private.norm_name(name) as nm, count(distinct day) as n from sj_private.chal_posts group by 1) d
                           on d.nm = sj_private.norm_name(m.name)
                   where m.teacher in (select jsonb_array_elements_text(v_list))
                   group by m.teacher) a) r;

  -- 📚 자습실: 최근 7일 이용 시간(이용 마친 예약만, 겹친 시간은 한 번만) 합계 ÷ 인원
  if not v_show then
    v_study := '[]'::jsonb;
  else
    select coalesce(jsonb_agg(jsonb_build_object('t', t, 'rank', rk) order by rk, t), '[]'::jsonb) into v_study
      from (select t, rank() over (order by avg_v desc) as rk
              from (select m.teacher as t, sum(coalesce(s.m, 0))::numeric / count(*) as avg_v
                      from sj_private.chal_member m
                      left join (
                        select n, sum(emax - smin)::int as m
                          from (select n, d, grp, min(sm) as smin, max(em) as emax
                                  from (select n, d, sm, em, sum(flag) over (partition by n, d order by sm, em) as grp
                                          from (select n, d, sm, em,
                                                       case when max(em) over (partition by n, d order by sm, em rows between unbounded preceding and 1 preceding) is null
                                                              or sm > max(em) over (partition by n, d order by sm, em rows between unbounded preceding and 1 preceding) then 1 else 0 end as flag
                                                  from (select sj_private.norm_name(user_name) as n, date as d, sj_private.tmin(start_time) as sm, sj_private.tmin(end_time) as em
                                                          from public.studio_reservations
                                                         where date >= v_from and date <= v_today::text and coalesce(user_name, '') <> ''
                                                           and (date < v_today::text or sj_private.tmin(end_time) <= v_nowm)) r
                                                 where em > sm) f) g
                                 group by n, d, grp) isl
                         group by n) s on s.n = sj_private.norm_name(m.name)
                     where m.teacher in (select jsonb_array_elements_text(v_list))
                     group by m.teacher) a) r;
  end if;

  return jsonb_build_object('ok', true, 'chal', v_chal, 'study', v_study, 'study_show', v_show);
end $$;
revoke all on function public.sj_public_teacher_rank() from public;
grant execute on function public.sj_public_teacher_rank() to anon, authenticated;
notify pgrst, 'reload schema';
select 'OK 홈페이지 반별 순위 준비 완료' as result;
