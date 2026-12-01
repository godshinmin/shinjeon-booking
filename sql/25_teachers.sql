-- 선생님(반)별 대항전: 수강생이 선생님을 선택 → 반별 작도·자습실 순위
-- 선택 목록: 신민철 원장 · 전채환 부원장 · 이서연 부원장 · 조소민/최유정/김여영/배기태 건축사 + (개인과외 / 해당없음)
create table if not exists sj_private.chal_teachers (id int primary key default 1 check (id = 1), list jsonb not null);
insert into sj_private.chal_teachers (id, list) values (1, '["신민철 원장","전채환 부원장","이서연 부원장","조소민 건축사","최유정 건축사","김여영 건축사","배기태 건축사"]'::jsonb) on conflict (id) do nothing;
create table if not exists sj_private.chal_member (name text primary key, teacher text not null, set_at timestamptz not null default now());
alter table sj_private.chal_teachers enable row level security;
alter table sj_private.chal_member enable row level security;

-- 목록 + 이름별 선택 (입장 코드가 있어야 볼 수 있어요)
create or replace function public.sj_chal_teacher_map(p_entry text) returns jsonb
language plpgsql security definer set search_path = pg_catalog, pg_temp as $$
begin
  if not sj_private.gate_chal(p_entry) then return sj_private.err('entry', '입장 코드 확인이 필요해요'); end if;
  return jsonb_build_object('ok', true,
    'teachers', (select list from sj_private.chal_teachers where id = 1),
    'extra', '["개인과외","해당없음"]'::jsonb,
    'map', coalesce((select jsonb_object_agg(name, teacher) from sj_private.chal_member), '{}'::jsonb));
end $$;

-- 내 선생님 고르기 (이름 + 비밀번호 확인, 처음 한 번만 · 바꾸려면 관리자에게)
create or replace function public.sj_chal_teacher_set(p_entry text, p_name text, p_pw text, p_teacher text) returns jsonb
language plpgsql security definer set search_path = pg_catalog, pg_temp as $$
declare v_name text := sj_private.norm_name(p_name); v_owner text; v_list jsonb;
begin
  if not sj_private.gate_chal(p_entry) then return sj_private.err('entry', '입장 코드 확인이 필요해요'); end if;
  select list into v_list from sj_private.chal_teachers where id = 1;
  if not (v_list ? p_teacher or p_teacher in ('개인과외', '해당없음')) then return sj_private.err('teacher', '목록에 있는 선생님을 선택해주세요'); end if;
  if coalesce(p_pw, '') !~ '^[0-9]{4}$' then return sj_private.err('pw', '비밀번호는 숫자 4자리예요.'); end if;
  select pw_hash into v_owner from sj_private.chal_posts where name = v_name order by created_at limit 1;
  if v_owner is null then return sj_private.err('not_found', '인증을 먼저 올려주세요.'); end if;
  if sj_private.fail_count('chalname', v_name, 10) >= 8 then return sj_private.err('locked', '잠시 후 다시 시도해주세요.'); end if;
  if extensions.crypt(p_pw, v_owner) <> v_owner then perform sj_private.fail_add('chalname', v_name); return sj_private.err('pw', '비밀번호가 달라요.'); end if;
  if exists (select 1 from sj_private.chal_member where name = v_name) then return sj_private.err('locked', '선생님 변경은 관리자에게 요청해주세요.'); end if;
  insert into sj_private.chal_member (name, teacher) values (v_name, p_teacher);
  return jsonb_build_object('ok', true, 'teacher', p_teacher);
end $$;

-- 관리자: 선생님 목록 바꾸기 / 참가자의 선생님 바꾸기
create or replace function public.sj_admin_chal_teachers(p_token text, p_list jsonb) returns jsonb
language plpgsql security definer set search_path = pg_catalog, pg_temp as $$
begin
  if not sj_private.admin_ok(p_token) then return sj_private.err('auth', '관리자 로그인이 필요해요'); end if;
  if jsonb_typeof(p_list) <> 'array' or jsonb_array_length(p_list) < 1 or jsonb_array_length(p_list) > 12 then return sj_private.err('list', '선생님은 1~12명으로 입력해주세요.'); end if;
  update sj_private.chal_teachers set list = p_list where id = 1;
  return jsonb_build_object('ok', true);
end $$;
create or replace function public.sj_admin_chal_member_teacher(p_token text, p_name text, p_teacher text) returns jsonb
language plpgsql security definer set search_path = pg_catalog, pg_temp as $$
declare v_name text := sj_private.norm_name(p_name); v_list jsonb;
begin
  if not sj_private.admin_ok(p_token) then return sj_private.err('auth', '관리자 로그인이 필요해요'); end if;
  select list into v_list from sj_private.chal_teachers where id = 1;
  if not (v_list ? p_teacher or p_teacher in ('개인과외', '해당없음')) then return sj_private.err('teacher', '목록에 있는 선생님을 선택해주세요'); end if;
  if not exists (select 1 from sj_private.chal_posts where name = v_name) then return sj_private.err('not_found', '그 이름으로 올린 인증이 없어요.'); end if;
  insert into sj_private.chal_member (name, teacher) values (v_name, p_teacher) on conflict (name) do update set teacher = excluded.teacher, set_at = now();
  return jsonb_build_object('ok', true);
end $$;

revoke all on function public.sj_chal_teacher_map(text) from public;
revoke all on function public.sj_chal_teacher_set(text, text, text, text) from public;
revoke all on function public.sj_admin_chal_teachers(text, jsonb) from public;
revoke all on function public.sj_admin_chal_member_teacher(text, text, text) from public;
grant execute on function public.sj_chal_teacher_map(text) to anon, authenticated;
grant execute on function public.sj_chal_teacher_set(text, text, text, text) to anon, authenticated;
grant execute on function public.sj_admin_chal_teachers(text, jsonb) to anon, authenticated;
grant execute on function public.sj_admin_chal_member_teacher(text, text, text) to anon, authenticated;
notify pgrst, 'reload schema';
select 'OK 선생님별 대항전 준비 완료' as result;
