-- =====================================================================
--  추가 ① 주민여가 신청 + 홈 제목 변경
--  이미 schema.sql을 실행한 Supabase에서, SQL Editor에 통째로 붙여넣고 Run 하세요. (한 번만)
--  보안 규칙은 자원봉사 신청과 같습니다: 신청 내용은 본인과 관리자만 봅니다.
-- =====================================================================

-- 여가 프로그램 목록 (관리자가 관리, 누구나 보기)
create table public.leisure_programs (
  id         bigint generated always as identity primary key,
  title      text not null check (char_length(title) between 1 and 60),
  schedule   text not null default '' check (char_length(schedule) <= 60),
  is_open    boolean not null default true,
  created_at timestamptz not null default now()
);

-- 여가 프로그램 신청 (개인정보: 본인과 관리자만)
create table public.leisure_applications (
  id             bigint generated always as identity primary key,
  user_id        uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  activity_id    bigint references public.leisure_programs(id) on delete set null,
  activity_title text not null default '',
  name           text not null check (char_length(name) between 1 and 30),
  phone          text not null check (phone ~ '^[0-9-]{9,15}$'),
  memo           text not null default '' check (char_length(memo) <= 500),
  consent        boolean not null check (consent),
  status         text not null default '접수' check (status in ('접수', '확인', '완료', '취소')),
  created_at     timestamptz not null default now()
);
create index on public.leisure_applications (user_id);

create or replace function public.leisure_fill_title()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  select p.title into new.activity_title from public.leisure_programs p
   where p.id = new.activity_id and p.is_open;
  if new.activity_title is null then
    raise exception '신청할 수 없는 프로그램입니다';
  end if;
  return new;
end $$;
create trigger leisure_fill_title before insert on public.leisure_applications
  for each row execute function public.leisure_fill_title();

-- 권한: 먼저 막고 필요한 칸만 엽니다
revoke all on public.leisure_programs, public.leisure_applications from anon, authenticated;
revoke all on function public.leisure_fill_title() from public, anon, authenticated;
grant select on public.leisure_programs to anon, authenticated;
grant insert (title, schedule, is_open), update (title, schedule, is_open), delete
  on public.leisure_programs to authenticated;
grant select, insert (activity_id, name, phone, memo, consent),
      update (status), delete on public.leisure_applications to authenticated;

alter table public.leisure_programs     enable row level security;
alter table public.leisure_applications enable row level security;

create policy "leisure: 누구나 읽기" on public.leisure_programs for select using (true);
create policy "leisure: 관리자 쓰기" on public.leisure_programs for all
  to authenticated using (public.is_admin()) with check (public.is_admin());

create policy "lapp: 본인 또는 관리자 읽기" on public.leisure_applications for select
  to authenticated using (user_id = auth.uid() or public.is_admin());
create policy "lapp: 본인 신청" on public.leisure_applications for insert
  to authenticated with check (user_id = auth.uid());
create policy "lapp: 관리자 상태 변경, 본인 취소" on public.leisure_applications for update
  to authenticated using (user_id = auth.uid() or public.is_admin())
  with check (public.is_admin() or (user_id = auth.uid() and status = '취소'));
create policy "lapp: 본인 또는 관리자 삭제" on public.leisure_applications for delete
  to authenticated using (user_id = auth.uid() or public.is_admin());

-- 처음 보일 예시 프로그램 (관리자 화면에서 바꾸거나 지울 수 있음)
insert into public.leisure_programs (title, schedule) values
  ('부모·자녀 요리교실', '모집 중 · 영유아 가정'),
  ('은퇴 후 인생설계 모임', '모집 예정 · 50~60대');

-- 홈 제목 변경
alter table public.site_settings alter column title set default '안녕하세요 남구종합사회복지관입니다.';
update public.site_settings set title = '안녕하세요 남구종합사회복지관입니다.'
 where id = 1 and title = '우리 동네 재능나눔';
