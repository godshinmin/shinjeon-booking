-- 보안 보완 ②-b: 연속 기록(streaks)은 이름이 '키'로 들어 있어서 31번에서 안 가려졌어요. 키도 가려요.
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
notify pgrst, 'reload schema';
select 'OK 연속 기록 이름 가림 적용' as result;
