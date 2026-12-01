-- 보안 1단계: 백업 + 자습실 표 잠금 + 평문 비밀번호 제거 + 수강생 삭제 보관
-- 자습실 앱·대시보드·학습 트래커 모두 영향 없어요 (자습실 앱은 함수(RPC)만 쓰고, 다른 앱은 이 두 표를 쓰지 않아요)
-- 1) 백업 (이미 있으면 건너뜀)
create table if not exists public.bak_20261201_students     as select * from public.students;
create table if not exists public.bak_20261201_settings     as select * from public.settings;
create table if not exists public.bak_20261201_reservations as select * from public.studio_reservations;
create table if not exists public.bak_20261201_locks        as select * from public.studio_locks;
alter table public.bak_20261201_students     enable row level security;
alter table public.bak_20261201_settings     enable row level security;
alter table public.bak_20261201_reservations enable row level security;
alter table public.bak_20261201_locks        enable row level security;
revoke all on public.bak_20261201_students, public.bak_20261201_settings, public.bak_20261201_reservations, public.bak_20261201_locks from public, anon, authenticated;

-- 2) 자습실 표 잠금
do $$
begin
  if to_regprocedure('public.sj_book(text,jsonb,text)') is null or to_regclass('sj_private.admin') is null then
    raise exception '자습실 서버 설정(1단계 SQL)이 안 끝났어요. 중단합니다.';
  end if;
  if (select count(*) from sj_private.admin) = 0 or (select count(*) from sj_private.secret where k = 'entry') = 0 then
    raise exception '관리자/입장 코드 설정이 비어 있어요. 중단합니다.';
  end if;
end $$;

update public.studio_reservations
   set pw_hash = extensions.crypt(user_pw, extensions.gen_salt('bf', 8))
 where pw_hash is null and coalesce(user_pw, '') <> '';

do $$
declare r record;
begin
  for r in select policyname, tablename from pg_policies where schemaname = 'public' and tablename in ('studio_reservations', 'studio_locks')
  loop execute format('drop policy %I on public.%I', r.policyname, r.tablename); end loop;
end $$;
alter table public.studio_reservations enable row level security;
alter table public.studio_locks enable row level security;
revoke all on public.studio_reservations, public.studio_locks from public, anon, authenticated;

-- 3) 평문 비밀번호 삭제 (해시가 다 만들어진 걸 확인한 뒤에만)
do $$
begin
  if exists (select 1 from public.studio_reservations where coalesce(user_pw, '') <> '' and pw_hash is null) then
    raise exception '해시가 없는 예약이 있어 평문 삭제를 중단합니다.';
  end if;
  update public.studio_reservations set user_pw = null where user_pw is not null;
  delete from public.settings where key = 'booking_admin_pw';
end $$;

-- 4) 수강생이 삭제되면 따로 보관 (사고 대비)
create table if not exists sj_private.students_deleted (id text, data jsonb, deleted_at timestamptz default now());
create or replace function sj_private.keep_deleted_student() returns trigger
language plpgsql security definer set search_path = pg_catalog, pg_temp as $$
begin
  insert into sj_private.students_deleted (id, data) values (old.id::text, to_jsonb(old));
  return old;
end $$;
drop trigger if exists keep_deleted_student on public.students;
create trigger keep_deleted_student before delete on public.students for each row execute function sj_private.keep_deleted_student();

notify pgrst, 'reload schema';
select '완료 · 예약 ' || (select count(*) from public.studio_reservations) || '건 유지, 평문 비밀번호 ' || (select count(*) from public.studio_reservations where coalesce(user_pw, '') <> '') || '건, 백업 수강생 ' || (select count(*) from public.bak_20261201_students) || '명' as result;
