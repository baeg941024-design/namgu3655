-- =====================================================================
--  우리 동네 재능나눔 · 저장소 설계 (Supabase SQL Editor에 통째로 붙여넣고 Run)
--
--  보안 원칙
--   · 재능 글, 복지관 소식, 봉사 활동 목록, 홈 화면 문구: 누구나 읽기
--   · 자원봉사 신청, 후원 상담, 문의: 쓴 본인과 관리자만 읽기
--   · 소식 등록, 홈 화면 수정, 답변, 신청 상태 변경: 관리자만
--   · 관리자 지정(is_admin)은 앱에서 바꿀 수 없고, Supabase 관리 화면에서만 가능
--  규칙은 저장소 자체(Row Level Security)에 걸려 있어서, 화면 코드를 조작해도 우회되지 않습니다.
-- =====================================================================

-- ---------- 회원 정보 ----------
create table public.profiles (
  id         uuid primary key references auth.users(id) on delete cascade,
  nickname   text not null default '이웃' check (char_length(nickname) between 1 and 30),
  is_admin   boolean not null default false,
  created_at timestamptz not null default now()
);

-- 지금 로그인한 사람이 관리자인지
create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select p.is_admin from public.profiles p where p.id = auth.uid()), false);
$$;

-- 카카오로 처음 로그인하면 회원 정보를 자동으로 만듭니다 (닉네임만 저장)
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, nickname)
  values (new.id, left(coalesce(
    nullif(new.raw_user_meta_data->>'nickname', ''),
    nullif(new.raw_user_meta_data->>'name', ''),
    nullif(new.raw_user_meta_data->>'full_name', ''),
    nullif(new.raw_user_meta_data->>'user_name', ''),
    '이웃'), 30));
  return new;
end $$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- 회원 탈퇴: 본인 계정과 본인이 남긴 모든 기록을 지웁니다
create or replace function public.delete_me()
returns void language sql security definer set search_path = '' as $$
  delete from auth.users where id = auth.uid();
$$;

-- ---------- 홈 화면 (제목, 소개 문구, 대표 사진) ----------
create table public.site_settings (
  id         int primary key default 1 check (id = 1),
  title      text not null default '우리 동네 재능나눔' check (char_length(title) <= 40),
  subtitle   text not null default '이웃의 재능을 나누고, 복지관 소식을 만나요' check (char_length(subtitle) <= 80),
  cover_path text,
  updated_at timestamptz not null default now()
);
insert into public.site_settings default values;

-- ---------- 재능나눔 글 ----------
create table public.talents (
  id          bigint generated always as identity primary key,
  user_id     uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  author_name text not null default '',
  kind        text not null default 'offer' check (kind in ('offer', 'request')),  -- 나눠요 / 필요해요
  title       text not null check (char_length(title) between 1 and 60),
  summary     text not null default '' check (char_length(summary) <= 60),          -- 예: 60대 · 주 1회 오전
  body        text not null default '' check (char_length(body) <= 2000),
  photo_path  text,
  created_at  timestamptz not null default now()
);
create index on public.talents (created_at desc);
create index on public.talents (user_id);

-- 작성자 이름은 회원 정보에서 자동으로 채웁니다 (남의 이름으로 못 쓰게)
create or replace function public.talents_fill_author()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  new.user_id := auth.uid();
  select p.nickname into new.author_name from public.profiles p where p.id = new.user_id;
  return new;
end $$;
create trigger talents_fill_author before insert on public.talents
  for each row execute function public.talents_fill_author();

-- 닉네임을 바꾸면 내 재능 글의 이름도 바꿉니다
create or replace function public.profiles_sync_name()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.nickname is distinct from old.nickname then
    update public.talents set author_name = new.nickname where user_id = new.id;
  end if;
  return new;
end $$;
create trigger profiles_sync_name after update on public.profiles
  for each row execute function public.profiles_sync_name();

-- ---------- 복지관 소식 ----------
create table public.news (
  id         bigint generated always as identity primary key,
  title      text not null check (char_length(title) between 1 and 80),
  status     text not null default '' check (char_length(status) <= 20),   -- 예: 모집 중
  target     text not null default '' check (char_length(target) <= 40),   -- 예: 영유아 가정
  body       text not null default '' check (char_length(body) <= 3000),
  photo_path text,
  created_at timestamptz not null default now()
);
create index on public.news (created_at desc);

-- ---------- 자원봉사 활동 목록 (관리자가 관리) ----------
create table public.volunteer_activities (
  id         bigint generated always as identity primary key,
  title      text not null check (char_length(title) between 1 and 60),
  schedule   text not null default '' check (char_length(schedule) <= 60),
  is_open    boolean not null default true,
  created_at timestamptz not null default now()
);

-- ---------- 자원봉사 신청 (개인정보: 본인과 관리자만) ----------
create table public.volunteer_applications (
  id             bigint generated always as identity primary key,
  user_id        uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  activity_id    bigint references public.volunteer_activities(id) on delete set null,
  activity_title text not null default '',
  name           text not null check (char_length(name) between 1 and 30),
  phone          text not null check (phone ~ '^[0-9-]{9,15}$'),
  available_time text not null default '' check (char_length(available_time) <= 100),
  memo           text not null default '' check (char_length(memo) <= 500),
  consent        boolean not null check (consent),
  status         text not null default '접수' check (status in ('접수', '확인', '완료', '취소')),
  created_at     timestamptz not null default now()
);
create index on public.volunteer_applications (user_id);

-- 신청한 활동 이름을 함께 남겨 둡니다 (활동이 나중에 지워져도 내역이 보이도록)
create or replace function public.applications_fill_title()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  select a.title into new.activity_title from public.volunteer_activities a
   where a.id = new.activity_id and a.is_open;
  if new.activity_title is null then
    raise exception '신청할 수 없는 봉사 활동입니다';
  end if;
  return new;
end $$;
create trigger applications_fill_title before insert on public.volunteer_applications
  for each row execute function public.applications_fill_title();

-- ---------- 후원 상담 신청 (개인정보: 본인과 관리자만) ----------
create table public.donation_consults (
  id             bigint generated always as identity primary key,
  user_id        uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  kind           text not null check (kind in ('정기 후원', '일시 후원', '물품 후원')),
  name           text not null check (char_length(name) between 1 and 30),
  phone          text not null check (phone ~ '^[0-9-]{9,15}$'),
  preferred_time text not null default '' check (char_length(preferred_time) <= 100),
  memo           text not null default '' check (char_length(memo) <= 500),
  consent        boolean not null check (consent),
  status         text not null default '접수' check (status in ('접수', '확인', '완료', '취소')),
  created_at     timestamptz not null default now()
);
create index on public.donation_consults (user_id);

-- ---------- 문의와 답변 (본인과 관리자만) ----------
create table public.inquiries (
  id          bigint generated always as identity primary key,
  user_id     uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  talent_id   bigint references public.talents(id) on delete set null,   -- 재능 연결 요청일 때
  body        text not null check (char_length(body) between 1 and 2000),
  answer      text check (char_length(answer) <= 2000),
  answered_at timestamptz,
  created_at  timestamptz not null default now()
);
create index on public.inquiries (user_id);

-- =====================================================================
--  권한: 먼저 모두 막고, 필요한 칸만 엽니다
-- =====================================================================
revoke all on public.profiles, public.site_settings, public.talents, public.news,
  public.volunteer_activities, public.volunteer_applications, public.donation_consults,
  public.inquiries from anon, authenticated;
revoke all on function public.is_admin(), public.delete_me(), public.handle_new_user(),
  public.talents_fill_author(), public.profiles_sync_name(), public.applications_fill_title()
  from public, anon, authenticated;
grant execute on function public.is_admin() to anon, authenticated;
grant execute on function public.delete_me() to authenticated;

-- 누구나 보는 것
grant select on public.site_settings, public.talents, public.news, public.volunteer_activities
  to anon, authenticated;
-- 로그인한 사람이 쓰는 칸 (작성자, 상태 같은 칸은 직접 못 넣음)
grant select, update (nickname) on public.profiles to authenticated;
grant insert (kind, title, summary, body, photo_path),
      update (kind, title, summary, body, photo_path), delete on public.talents to authenticated;
grant select, insert (activity_id, name, phone, available_time, memo, consent),
      update (status), delete on public.volunteer_applications to authenticated;
grant select, insert (kind, name, phone, preferred_time, memo, consent),
      update (status), delete on public.donation_consults to authenticated;
grant select, insert (talent_id, body), update (answer, answered_at), delete
  on public.inquiries to authenticated;
-- 관리자 전용 표 (아래 규칙이 관리자만 통과시킴)
grant update (title, subtitle, cover_path, updated_at) on public.site_settings to authenticated;
grant insert (title, status, target, body, photo_path),
      update (title, status, target, body, photo_path), delete on public.news to authenticated;
grant insert (title, schedule, is_open), update (title, schedule, is_open), delete
  on public.volunteer_activities to authenticated;

-- =====================================================================
--  행 단위 보안 규칙 (Row Level Security)
-- =====================================================================
alter table public.profiles               enable row level security;
alter table public.site_settings          enable row level security;
alter table public.talents                enable row level security;
alter table public.news                   enable row level security;
alter table public.volunteer_activities   enable row level security;
alter table public.volunteer_applications enable row level security;
alter table public.donation_consults      enable row level security;
alter table public.inquiries              enable row level security;

-- 회원 정보: 본인 것만 (관리자는 모두), 닉네임은 본인만 수정
create policy "profiles: 본인 또는 관리자 읽기" on public.profiles for select
  to authenticated using (id = auth.uid() or public.is_admin());
create policy "profiles: 본인 닉네임 수정" on public.profiles for update
  to authenticated using (id = auth.uid()) with check (id = auth.uid());

-- 홈 화면
create policy "settings: 누구나 읽기" on public.site_settings for select using (true);
create policy "settings: 관리자 수정" on public.site_settings for update
  to authenticated using (public.is_admin()) with check (public.is_admin());

-- 재능 글: 누구나 읽기, 본인이 쓰고 고치고 지우기, 관리자는 지우기 가능
create policy "talents: 누구나 읽기" on public.talents for select using (true);
create policy "talents: 로그인한 본인이 쓰기" on public.talents for insert
  to authenticated with check (user_id = auth.uid());
create policy "talents: 본인 수정" on public.talents for update
  to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "talents: 본인 또는 관리자 삭제" on public.talents for delete
  to authenticated using (user_id = auth.uid() or public.is_admin());

-- 소식, 봉사 활동 목록: 누구나 읽기, 관리자만 쓰기
create policy "news: 누구나 읽기" on public.news for select using (true);
create policy "news: 관리자 쓰기" on public.news for all
  to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "activities: 누구나 읽기" on public.volunteer_activities for select using (true);
create policy "activities: 관리자 쓰기" on public.volunteer_activities for all
  to authenticated using (public.is_admin()) with check (public.is_admin());

-- 자원봉사 신청: 본인과 관리자만 보기, 본인은 '취소'로만 바꿀 수 있음
create policy "vol: 본인 또는 관리자 읽기" on public.volunteer_applications for select
  to authenticated using (user_id = auth.uid() or public.is_admin());
create policy "vol: 본인 신청" on public.volunteer_applications for insert
  to authenticated with check (user_id = auth.uid());
create policy "vol: 관리자 상태 변경, 본인 취소" on public.volunteer_applications for update
  to authenticated using (user_id = auth.uid() or public.is_admin())
  with check (public.is_admin() or (user_id = auth.uid() and status = '취소'));
create policy "vol: 본인 또는 관리자 삭제" on public.volunteer_applications for delete
  to authenticated using (user_id = auth.uid() or public.is_admin());

-- 후원 상담: 같은 규칙
create policy "don: 본인 또는 관리자 읽기" on public.donation_consults for select
  to authenticated using (user_id = auth.uid() or public.is_admin());
create policy "don: 본인 신청" on public.donation_consults for insert
  to authenticated with check (user_id = auth.uid());
create policy "don: 관리자 상태 변경, 본인 취소" on public.donation_consults for update
  to authenticated using (user_id = auth.uid() or public.is_admin())
  with check (public.is_admin() or (user_id = auth.uid() and status = '취소'));
create policy "don: 본인 또는 관리자 삭제" on public.donation_consults for delete
  to authenticated using (user_id = auth.uid() or public.is_admin());

-- 문의: 본인과 관리자만 보기, 답변은 관리자만
create policy "inq: 본인 또는 관리자 읽기" on public.inquiries for select
  to authenticated using (user_id = auth.uid() or public.is_admin());
create policy "inq: 본인 문의" on public.inquiries for insert
  to authenticated with check (user_id = auth.uid() and answer is null and answered_at is null);
create policy "inq: 관리자 답변" on public.inquiries for update
  to authenticated using (public.is_admin()) with check (public.is_admin());
create policy "inq: 본인 또는 관리자 삭제" on public.inquiries for delete
  to authenticated using (user_id = auth.uid() or public.is_admin());

-- =====================================================================
--  사진 보관함 (공개 사진만 올립니다: 재능 글, 소식, 대표 사진)
--  각자 자기 폴더(회원 번호)에만 올릴 수 있고, 3MB 이하 사진만 받습니다.
-- =====================================================================
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('photos', 'photos', true, 3145728, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

create policy "photos: 본인 폴더에 올리기" on storage.objects for insert
  to authenticated with check (
    bucket_id = 'photos' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "photos: 본인 또는 관리자 읽기(목록)" on storage.objects for select
  to authenticated using (
    bucket_id = 'photos' and ((storage.foldername(name))[1] = auth.uid()::text or public.is_admin()));
create policy "photos: 본인 또는 관리자 삭제" on storage.objects for delete
  to authenticated using (
    bucket_id = 'photos' and ((storage.foldername(name))[1] = auth.uid()::text or public.is_admin()));

-- 처음 시작할 때 보일 봉사 활동 (시안의 예시와 같음, 관리자 화면에서 바꿀 수 있음)
insert into public.volunteer_activities (title, schedule) values
  ('도시락 배달 봉사', '매주 수요일 오전'),
  ('어르신 말벗 봉사', '월 2회 · 시간 협의');

-- =====================================================================
--  ▶ 이어서 supabase/02_leisure.sql 도 실행하세요 (주민여가 신청, 홈 제목)
-- =====================================================================
