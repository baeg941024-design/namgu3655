# 남구종합사회복지관 주민 앱: 설치 안내

시안의 디자인과 메뉴는 그대로 두고, 실제로 동작하는 웹앱으로 만들었습니다.

## 폴더 안의 파일

| 파일 | 하는 일 |
|---|---|
| `index.html` | 앱 화면 전체 (홈, 복지관 소식, 재능나눔, 주민여가, 자원봉사, 후원, 문의, 내 정보, 관리) |
| `config.js` | **직접 채울 설정** (Supabase 주소와 키, 복지관 이름, 연락처) |
| `privacy.html` | 개인정보처리방침 **초안** (복지관 기준으로 확인 후 사용) |
| `supabase/schema.sql` | 저장소 설계와 보안 규칙 (Supabase에 한 번 붙여넣기) |
| `supabase/02_leisure.sql` | 추가: 주민여가 신청 표와 홈 제목 (schema.sql 다음에 한 번 실행) |
| `vendor/supabase.js` | Supabase 연결 도구 (손대지 않아도 됩니다) |

## 누가 무엇을 볼 수 있나요

| 내용 | 보는 사람 | 쓰는 사람 |
|---|---|---|
| 재능 글, 복지관 소식, 여가·봉사 프로그램 목록 | 누구나 (로그인 없이) | 재능 글: 로그인한 주민 / 소식·프로그램: 관리자 |
| 주민여가 신청, 자원봉사 신청, 후원 상담, 문의 | **본인과 관리자만** | 로그인한 주민 |
| 답변, 신청 상태 변경, 홈 꾸미기 | 관리자 | 관리자 |

이 규칙은 화면이 아니라 **저장소 자체**에 걸려 있어서, 누가 화면을 조작해도 남의 정보를 꺼낼 수 없습니다.

---

## 설치 순서 (처음 한 번, 1시간 정도)

### 1단계. Supabase 프로젝트 만들기 (무료)

1. <https://supabase.com> 에 가입하고 **New project**를 누릅니다.
2. 이름은 자유롭게 정하고, **Region은 `Northeast Asia (Seoul)`** 을 고릅니다.
3. 데이터베이스 비밀번호는 안전한 곳에 적어 둡니다.

### 2단계. 저장소 설계 넣기

1. 왼쪽 메뉴 **SQL Editor** → **New query**를 누릅니다.
2. `supabase/schema.sql` 내용을 통째로 붙여넣고 **Run**을 누릅니다.
3. "Success"가 나오면 됩니다.
4. 같은 방법으로 `supabase/02_leisure.sql`도 붙여넣고 **Run**을 누릅니다. **Table Editor**에 표 10개가 보여요.

### 3단계. config.js 채우기

1. Supabase **Project Settings → API** (또는 Data API)에서 두 값을 복사합니다.
   - **Project URL** → `supabaseUrl`
   - **anon public** 키 → `supabaseAnonKey`
2. `config.js`를 메모장으로 열어 붙여넣고, 복지관 이름, 연락처, 보호책임자도 고칩니다.

> anon 키는 공개돼도 괜찮은 키입니다. **`service_role` 키는 절대 넣지 마세요.** (모든 보안 규칙을 무시하는 키입니다)

### 4단계. 카카오 로그인 연결

**카카오 개발자 사이트** (<https://developers.kakao.com>)

1. 로그인 → **내 애플리케이션 → 애플리케이션 추가하기** (앱 이름: 복지관 앱 이름)
2. **앱 키**에서 **REST API 키**를 복사해 둡니다.
3. **카카오 로그인 → 활성화 설정 ON**
4. **Redirect URI**에 아래 주소를 넣습니다. (`abcd…`는 내 Supabase 주소)
   `https://abcdefghijk.supabase.co/auth/v1/callback`
5. **동의항목**: `닉네임`은 필수 동의로 설정합니다.
   - `카카오계정(이메일)`은 Supabase가 기본으로 요청하는 항목이라, 설정하지 않으면 로그인할 때 오류(KOE205)가 납니다.
   - 이메일 항목은 **비즈 앱 전환**이 필요할 수 있습니다. 개인 개발자도 앱 설정에서 무료로 전환할 수 있어요.
   - 전환 후 이메일을 **선택 동의**로 설정합니다.
6. **보안 → Client Secret → 코드 생성**, 활성화 상태를 **사용함**으로 바꾸고 코드를 복사합니다.
7. **플랫폼 → Web**에 5단계에서 받을 앱 주소를 등록합니다.

**Supabase**

1. **Authentication → Sign In / Providers → Kakao**를 켭니다.
2. `Client ID`에 **REST API 키**, `Client Secret`에 **Client Secret 코드**를 넣고 저장합니다.
3. 이메일 없이 가입을 허용하는 옵션(Allow users without an email)이 보이면 켜 둡니다.

카카오 화면 이름은 자주 바뀌니, 메뉴 위치가 다르면 비슷한 이름을 찾아 주세요.

### 5단계. 앱 주소 만들기 (무료 호스팅)

**Cloudflare Pages** 기준 (Netlify도 비슷합니다)

1. <https://dash.cloudflare.com> 가입 → **Workers & Pages → Create → Pages → Upload assets**
2. 이 폴더(`index.html`이 들어 있는 폴더)를 통째로 끌어다 놓고 **Deploy**를 누릅니다.
3. `https://프로젝트이름.pages.dev` 같은 주소가 생깁니다.

그다음 이 주소를 두 곳에 알려 줍니다.

- **Supabase → Authentication → URL Configuration**: `Site URL`과 `Redirect URLs`에 앱 주소를 넣습니다.
- **카카오 개발자 사이트 → 플랫폼 → Web**: 사이트 도메인에 앱 주소를 넣습니다.

앱을 고친 뒤에는 Cloudflare에서 같은 프로젝트에 **새로 업로드**하면 바로 바뀝니다.

### 6단계. 관리자 2명 지정

1. 관리자가 될 담당자 두 분이 앱에서 **카카오로 로그인**을 한 번씩 합니다.
2. Supabase **Table Editor → profiles** 표를 엽니다.
3. 두 분의 줄에서 `is_admin` 칸을 **true**로 바꾸고 저장합니다. (닉네임과 가입 시각으로 찾으세요)
4. 앱을 새로 고치면 아래 메뉴에 **🛠 관리**가 나타납니다.

관리자 지정은 앱 안에서는 바꿀 수 없고, Supabase 관리 화면에서만 바꿀 수 있습니다.

### 7단계. 공개 전 확인

- [ ] 일반 주민 계정으로 봉사 신청 → **다른 주민 계정**의 [내 정보]에 보이지 않는지
- [ ] 관리자 계정 [관리 → 봉사 신청]에는 보이는지
- [ ] 문의 → 관리자가 답변 → 주민 [내 정보]에 답변이 보이는지
- [ ] `privacy.html` 내용을 복지관 기준으로 확인했는지 (보관 기간, 보호책임자, 시행일)
- [ ] [관리 → 홈 꾸미기]에서 대표 사진과 제목을 넣었는지

---

## 운영할 때 알아 둘 점

**무료 요금제 일시 정지.** 일주일 동안 아무도 접속하지 않으면 Supabase가 멈춥니다. Supabase 관리 화면에서 **Restore**를 누르면 다시 켜집니다. 이용자가 꾸준해지면 Pro 요금제(월 약 25달러)로 올리는 것을 권합니다.

**보관 기간이 지난 기록 지우기.** 개인정보처리방침에 적은 기간(기본 1년)이 지나면 지워야 합니다. 몇 달에 한 번 **SQL Editor**에서 아래를 실행하세요.

```sql
delete from volunteer_applications where status in ('완료','취소') and created_at < now() - interval '1 year';
delete from leisure_applications   where status in ('완료','취소') and created_at < now() - interval '1 year';
delete from donation_consults      where status in ('완료','취소') and created_at < now() - interval '1 year';
delete from inquiries              where answer is not null        and created_at < now() - interval '1 year';
```

관리자 화면의 각 신청에 있는 **기록 삭제** 버튼으로 한 건씩 지울 수도 있습니다.

**재능 연결.** 주민끼리 연락처를 직접 주고받지 않도록, 재능 글의 "연결 요청"은 **복지관에 문의로 들어옵니다**. 관리자가 [관리 → 문의 답변]에서 확인하고 두 분을 연결해 주세요.

**공개 범위 바꾸기.** 나중에 재능 글을 회원만 보게 하고 싶으면 알려 주세요. 보안 규칙 몇 줄만 바꾸면 됩니다.
