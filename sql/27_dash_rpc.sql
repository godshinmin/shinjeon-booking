-- 보안 2단계: 대시보드용 서버 함수 (표는 아직 안 잠가요 → 지금 실행해도 옛 대시보드가 그대로 동작)
-- 대시보드 비밀번호는 지금 쓰던 번호(없으면 0000)를 그대로 암호화해서 옮겨요. 이후 설정에서 바꾸세요.
do $$
declare t text;
begin
  select data_type into t from information_schema.columns where table_schema='public' and table_name='students' and column_name='id';
  if t is null or t not in ('text','character varying') then raise exception 'students.id 형식이 예상과 달라요(%). 중단 — Claude에게 알려주세요', t; end if;
  select data_type into t from information_schema.columns where table_schema='public' and table_name='students' and column_name='data';
  if t is null or t not in ('json','jsonb') then raise exception 'students.data 형식이 예상과 달라요(%). 중단 — Claude에게 알려주세요', t; end if;
  select data_type into t from information_schema.columns where table_schema='public' and table_name='students' and column_name='updated_at';
  if t is null then raise exception 'students.updated_at 이 없어요. 중단 — Claude에게 알려주세요'; end if;
  select data_type into t from information_schema.columns where table_schema='public' and table_name='settings' and column_name='value';
  if t is null or t not in ('text','character varying') then raise exception 'settings.value 형식이 예상과 달라요(%). 중단 — Claude에게 알려주세요', t; end if;
end $$;

create table if not exists sj_private.dash_admin (id int primary key default 1 check (id = 1), pw_hash text not null);
insert into sj_private.dash_admin (id, pw_hash)
select 1, extensions.crypt(coalesce(nullif((select value::text from public.settings where key = 'teacher_password' limit 1), ''), '0000'), extensions.gen_salt('bf', 8))
on conflict (id) do nothing;

create or replace function public.sj_dash_login(p_pw text) returns jsonb
language plpgsql security definer set search_path = pg_catalog, pg_temp as $$
declare ip text := sj_private.client_ip(); a record; tok text;
begin
  if sj_private.fail_count('dash', ip, 10) >= 5 or sj_private.fail_count('dash', null, 60) >= 40 then return sj_private.err('locked', '비밀번호를 여러 번 틀렸어요. 10분 뒤에 다시 시도해주세요.'); end if;
  select * into a from sj_private.dash_admin where id = 1;
  if not found or extensions.crypt(coalesce(p_pw, ''), a.pw_hash) <> a.pw_hash then
    perform sj_private.fail_add('dash', ip);
    return sj_private.err('wrong', '비밀번호가 틀렸어요');
  end if;
  delete from sj_private.fail where kind = 'dash' and k = ip;
  tok := encode(extensions.gen_random_bytes(24), 'hex');
  insert into sj_private.sessions (token_hash, expires_at) values (encode(sha256(convert_to(tok, 'UTF8')), 'hex'), now() + interval '24 hours');
  return jsonb_build_object('ok', true, 'token', tok);
end $$;

create or replace function public.sj_dash_change_pw(p_token text, p_old text, p_new text) returns jsonb
language plpgsql security definer set search_path = pg_catalog, pg_temp as $$
declare a record; ip text := sj_private.client_ip();
begin
  if not sj_private.admin_ok(p_token) then return sj_private.err('auth', '로그인이 필요해요'); end if;
  if length(coalesce(p_new, '')) < 4 then return sj_private.err('short', '새 비밀번호는 4자 이상이에요'); end if;
  if sj_private.fail_count('dash', ip, 10) >= 5 then return sj_private.err('locked', '잠시 후 다시 시도해주세요.'); end if;
  select * into a from sj_private.dash_admin where id = 1;
  if not found or extensions.crypt(coalesce(p_old, ''), a.pw_hash) <> a.pw_hash then perform sj_private.fail_add('dash', ip); return sj_private.err('wrong', '현재 비밀번호 오류'); end if;
  update sj_private.dash_admin set pw_hash = extensions.crypt(p_new, extensions.gen_salt('bf', 8)) where id = 1;
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.sj_dash_students(p_token text) returns jsonb
language plpgsql security definer set search_path = pg_catalog, pg_temp as $$
begin
  if not sj_private.admin_ok(p_token) then return sj_private.err('auth', '로그인이 필요해요'); end if;
  return jsonb_build_object('ok', true, 'rows', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'data', s.data, 'updated_at', s.updated_at) order by s.updated_at) from public.students s), '[]'::jsonb));
end $$;

create or replace function public.sj_dash_student_get(p_token text, p_id text) returns jsonb
language plpgsql security definer set search_path = pg_catalog, pg_temp as $$
declare r jsonb;
begin
  if not sj_private.admin_ok(p_token) then return sj_private.err('auth', '로그인이 필요해요'); end if;
  select jsonb_build_object('id', s.id, 'data', s.data) into r from public.students s where s.id = p_id;
  if r is null then return sj_private.err('not_found', '없는 ID예요'); end if;
  return jsonb_build_object('ok', true, 'row', r);
end $$;

-- 로그인 없이: 수강생 ID를 아는 1명의 결과서만 (상담기록은 빼고 줘요)
create or replace function public.sj_dash_student_view(p_id text) returns jsonb
language plpgsql security definer set search_path = pg_catalog, pg_temp as $$
declare r jsonb; ip text := sj_private.client_ip();
begin
  if sj_private.fail_count('dashid', ip, 10) >= 20 then return sj_private.err('locked', '잠시 후 다시 시도해주세요.'); end if;
  select jsonb_build_object('id', s.id, 'data', to_jsonb(s.data) - 'counseling') into r from public.students s where s.id = left(coalesce(p_id, ''), 80);
  if r is null then perform sj_private.fail_add('dashid', ip); return sj_private.err('not_found', '없는 ID예요'); end if;
  return jsonb_build_object('ok', true, 'row', r);
end $$;

create or replace function public.sj_dash_student_save(p_token text, p_id text, p_data jsonb) returns jsonb
language plpgsql security definer set search_path = pg_catalog, pg_temp as $$
begin
  if not sj_private.admin_ok(p_token) then return sj_private.err('auth', '로그인이 필요해요'); end if;
  if coalesce(p_id, '') = '' or length(p_id) > 80 then return sj_private.err('id', 'ID 오류'); end if;
  insert into public.students (id, data, updated_at) values (p_id, p_data, now())
  on conflict (id) do update set data = excluded.data, updated_at = excluded.updated_at;
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.sj_dash_student_delete(p_token text, p_id text) returns jsonb
language plpgsql security definer set search_path = pg_catalog, pg_temp as $$
begin
  if not sj_private.admin_ok(p_token) then return sj_private.err('auth', '로그인이 필요해요'); end if;
  delete from public.students where id = p_id;
  return jsonb_build_object('ok', true);
end $$;

-- 반 일정·숙제 종류·강사 배정 같은 설정(sj_ 로 시작하는 것만, 비밀번호는 제외)
create or replace function public.sj_dash_cfg_public() returns jsonb
language plpgsql security definer set search_path = pg_catalog, pg_temp as $$
begin
  return jsonb_build_object('ok', true, 'values', coalesce((select jsonb_object_agg(key, value::text) from public.settings where key like 'sj\_%'), '{}'::jsonb));
end $$;

create or replace function public.sj_dash_cfg_set(p_token text, p_key text, p_value text) returns jsonb
language plpgsql security definer set search_path = pg_catalog, pg_temp as $$
begin
  if not sj_private.admin_ok(p_token) then return sj_private.err('auth', '로그인이 필요해요'); end if;
  if p_key not like 'sj\_%' or length(p_key) > 60 then return sj_private.err('key', '허용되지 않는 설정이에요'); end if;
  insert into public.settings (key, value) values (p_key, p_value) on conflict (key) do update set value = excluded.value;
  return jsonb_build_object('ok', true);
end $$;

revoke all on function public.sj_dash_login(text), public.sj_dash_change_pw(text, text, text), public.sj_dash_students(text), public.sj_dash_student_get(text, text), public.sj_dash_student_view(text), public.sj_dash_student_save(text, text, jsonb), public.sj_dash_student_delete(text, text), public.sj_dash_cfg_public(), public.sj_dash_cfg_set(text, text, text) from public;
grant execute on function public.sj_dash_login(text), public.sj_dash_change_pw(text, text, text), public.sj_dash_students(text), public.sj_dash_student_get(text, text), public.sj_dash_student_view(text), public.sj_dash_student_save(text, text, jsonb), public.sj_dash_student_delete(text, text), public.sj_dash_cfg_public(), public.sj_dash_cfg_set(text, text, text) to anon, authenticated;
notify pgrst, 'reload schema';
select 'OK 대시보드 서버 함수 준비 완료' as result;
