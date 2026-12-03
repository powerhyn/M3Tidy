# M3Tidy

**적어 둔 할 일이 조용히 잊히지 않게 하는, 가벼운 할 일 앱.**
매일 아침 어제 못 끝낸 일을 하나씩 정리해야 하루가 시작됩니다. 계속 들고 갈 일은 손으로 다시 적고, 그럴 가치가 없는 일은 지웁니다.

> A lightweight to-do app for macOS (with Android and iOS companions) that makes you face yesterday's unfinished tasks every morning: rewrite them by hand, postpone, split, or delete. Inspired by the migration step of the Bullet Journal method. Plain Markdown files, synced through your own Dropbox app folder.

![아침 정리: 못 끝낸 일을 원문을 보며 다시 적기](docs/images/mac-review-migrate.png)

---

## 왜 만들었나

할 일 앱에 적어 둔 일은 금방 목록 아래로 가라앉습니다. 미완료 항목이 쌓여 가는데 다시 보지 않으니 조용히 잊힙니다.

M3Tidy는 그걸 막으려고 **매일 아침 정리를 강제**합니다. 맥 잠금을 풀면 화면 전체를 덮는 정리 화면이 뜨고, 어제 못 끝낸 일을 모두 처리해야 "오늘 시작" 버튼이 켜집니다.

## 불렛저널에서 영감 받은 부분

M3Tidy는 [불렛저널(Bullet Journal®)](https://bulletjournal.com) 방법 중 **마이그레이션(옮겨 적기)** 아이디어를 가져와 디지털로 다시 만든 앱입니다. 정식 불렛저널 구현이 아니고, 불렛저널과 아무 관계도 없습니다.

| 불렛저널 | M3Tidy |
|---|---|
| 못 끝낸 일을 새 페이지에 **손으로 다시 옮겨 적는다**. 적는 수고 때문에 "이걸 정말 할 건가?"를 따지게 된다 | "오늘로 옮기기"는 원문을 보며 **직접 다시 타이핑**해야 한다. 붙여넣기·드래그는 막혀 있고, 원문과 80% 이상 같아야 통과한다 |
| 할 일마다 옮기기(>) · 미래 기록으로 미루기(<) · 지우기를 고른다 | 할 일마다 **오늘로 옮기기 · 미루기(날짜 지정) · 쪼개기 · 지우기** 중 하나를 반드시 고른다 |
| 계속 옮기기만 하는 일은 다시 생각해 본다 | 옮길 때마다 `↻N`이 오르고, **3번 넘게 옮긴 일은 빨간색**으로 쪼개기·지우기를 권한다 |
| 주로 월말에 정리한다 | **매일 아침**, 그날 처음 잠금을 풀 때 강제로 정리한다 |

불렛저널의 일정·메모 기호, 색인, 월간 기록, 주제별 모음, 돌아보기 같은 부분은 들어 있지 않습니다. 대신 받은편지함, 마감 날짜, 폰 동기화처럼 할 일 앱에 필요한 기능을 더했습니다.

## 기능

### 아침 정리 (맥)

- 그날(기록일) 처음 **잠금 해제·잠자기 해제·로그인**할 때 모든 모니터를 덮는 정리 화면이 뜹니다. ⌘Tab과 Dock도 막습니다.
- 정리 대상
  - 어제 못 끝낸 일
  - 날짜가 된 예정(미룬 일)
  - 폰에서 넣은 받은편지함 항목
- 급할 때는 **"1시간 뒤 다시"**를 하루 한 번 쓸 수 있습니다.
- 정리 도중 앱이 꺼져도 진행 상황을 기억했다가 이어서 합니다.

![아침 정리 화면](docs/images/mac-review.png)

### 할 일 목록

- **플로팅 창**: 항상 맨 위에 떠 있는 작은 창입니다. 모든 Space와 전체화면 앱 위에도 보입니다. 체크로 완료하고, 더블클릭으로 고치고, 접으면 남은 일 3개만 보입니다.
- **마감 날짜**: 할 일을 추가할 때 마감 날짜를 고를 수 있습니다. 안 고르면 ASAP(가능한 한 빨리)입니다.
  - 목록 순서는 마감 없는 일(ASAP)이 먼저 적은 순서대로, 그다음 마감이 가까운 순서입니다.
  - 지난 일은 빨간 "N일 지남", 오늘·내일까지인 일은 주황색으로 보입니다.
- **빠른 추가**: 어디서든 `⌃⌥Space`(바꿀 수 있음)로 할 일을 바로 적습니다.
- **메뉴 막대 배지**: 남은 할 일 수를 빨간 배지로 보여 줍니다.

<p>
  <img src="docs/images/mac-floating-light.png" width="300" alt="플로팅 창 (라이트)">
  <img src="docs/images/mac-floating-dark.png" width="300" alt="플로팅 창 (다크)">
</p>

<p>
  <img src="docs/images/mac-quick-add.png" width="560" alt="빠른 추가와 마감 날짜 고르기">
  <img src="docs/images/mac-floating-collapsed.png" width="300" alt="접힌 플로팅 창">
</p>

### 폰 앱 (안드로이드 · iOS)

- 맥과 같은 오늘 목록을 보고 체크합니다.
- 생각난 일은 마감 날짜와 함께 **받은편지함**에 넣습니다. 받은편지함 항목은 다음 날 아침 맥에서 정리합니다.
- 안드로이드는 다른 앱의 **공유 → Tidy**로도 넣을 수 있고, 오프라인에서 한 일은 모아 두었다가 연결되면 보냅니다. **홈 화면 위젯**도 있습니다.
- 아침 정리는 맥에서만 합니다. 폰은 가볍게 보고, 체크하고, 넣는 용도입니다.

#### 안드로이드 홈 화면 위젯

- 오늘 남은 할 일을 앱과 같은 순서(ASAP 먼저, 그다음 마감순)로 보여 줍니다. 마감 칩과 `↻N`도 함께 나옵니다.
- 동그라미를 누르면 바로 완료됩니다. 오프라인이면 모아 두었다가 연결되면 보냅니다.
- `+`를 누르면 앱이 열리면서 받은편지함 추가 칸에 바로 입력할 수 있습니다.
- 크기를 자유롭게 바꿀 수 있고(기본 3×2), 라이트·다크와 고른 언어를 따릅니다. 30분마다 스스로 새로 받아 옵니다.

<p>
  <img src="docs/images/android-widget-light.png" width="300" alt="안드로이드 위젯 (라이트)">
  <img src="docs/images/android-widget-dark.png" width="300" alt="안드로이드 위젯 (다크)">
</p>

<p>
  <img src="docs/images/ios-light.png" width="260" alt="iOS 오늘 화면 (라이트)">
  <img src="docs/images/ios-dark.png" width="260" alt="iOS 오늘 화면 (다크)">
</p>

### 설정

- **언어**: 한국어(기본) · English · 简体中文 · 日本語. 시스템 언어와 상관없이 기기마다 고릅니다.
- **하루 시작 시각**(기본 06:00): 이 시각 전은 전날로 봅니다. 새벽 1시에 적은 일은 전날 일입니다. 맥과 폰이 같은 값을 씁니다.
- **로그인 시 자동 실행**, 빠른 추가 단축키

![맥 설정 창](docs/images/mac-settings.png)

## 데이터: 그냥 마크다운 파일

모든 데이터는 평범한 `.md` 파일입니다. 다른 편집기로 열어 고쳐도 되고, 앱이 모르는 줄은 그대로 둡니다.

```
할일/
├── 2026-12-03.md     날짜 파일: 그날의 할 일
├── 예정.md           날짜를 정해 미룬 일
├── 받은편지함.md      폰에서 넣은 일
├── 설정.md           맥·폰이 함께 쓰는 설정
└── 보관/2026/        30일 지난 날짜 파일(지우지 않고 옮김)
```

```markdown
- [ ] 분기 보고서 초안 작성 📅 2026-12-05 (↻2)
- [ ] 운동 30분
- [x] 치과 예약 전화
```

- `📅 날짜`는 마감, `(↻N)`은 지금까지 옮긴 횟수입니다.
- 예정 파일은 `- [ ] 2026-12-10 | 세금 신고 (↻1)`처럼 "다시 볼 날짜 | 내용" 형식입니다.

### 동기화

- 맥·폰이 **Dropbox API를 직접** 호출합니다(맥·iOS는 외부 SDK 없음).
- Dropbox 앱은 **App folder 권한**으로 등록하므로, 앱은 `Dropbox/Apps/M3Tidy/` 밖의 파일을 기술적으로 볼 수 없습니다.
- 로그인은 OAuth PKCE 방식이라 App secret이 필요 없습니다. 토큰은 키체인(맥·iOS)이나 앱 전용 저장소(안드로이드)에 둡니다.
- 맥은 파일마다 3방향 줄 단위 병합을 하고, 폰은 "내려받기 → 바꾸기 → 내가 본 버전일 때만 올리기"로 충돌을 피합니다.

## 저장소 구조

| 폴더 | 내용 |
|---|---|
| `TidyCore/` | 핵심 로직 Swift 패키지: 파일 형식, 하루 경계, 유사도, 정리 세션, 동기화 엔진. 단위 테스트 포함 |
| `App/` | 맥 앱 (SwiftUI + AppKit, 메뉴 막대 전용) |
| `ios/` | iOS 앱 (SwiftUI, TidyCore 공유) |
| `android/` | 안드로이드 앱 (Kotlin + Jetpack Compose) |
| `docs/` | 설계 명세(`SPEC.md`), 수동 확인 목록, 스크린샷 |
| `design/` | 처음 만든 HTML 화면 시안 |

## 빌드

### 준비물

- 맥 앱: macOS 14+, Xcode 16+, [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)
- iOS 앱: iOS 17+
- 안드로이드 앱: JDK 21, Android SDK, Android 8.0(API 26)+

### Dropbox 앱 등록 (직접 빌드할 때)

1. [Dropbox 개발자 콘솔](https://www.dropbox.com/developers/apps)에서 앱을 만듭니다: **Scoped access → App folder**.
2. Permissions에서 `files.metadata.read`, `files.content.read`, `files.content.write`를 켭니다.
3. OAuth2 Redirect URIs에 `http://localhost:53682/dropbox-auth`(맥)를 추가합니다.
4. 받은 App key로 아래 자리를 바꿉니다.
   - `App/Dropbox/DropboxAuth.swift`
   - `ios/App/Dropbox.swift`
   - `ios/project.yml`의 URL 스킴 `db-<App key>`
   - `android/.../data/Repository.kt`
   - `android/app/src/main/AndroidManifest.xml`의 스킴 `db-<App key>`

`project.yml`, `ios/project.yml`의 `DEVELOPMENT_TEAM`도 본인 Apple 개발팀 ID로 바꿔야 서명됩니다.

### 명령

```bash
# 핵심 로직 테스트
cd TidyCore && swift test

# 맥: 빌드해서 /Applications에 설치하고 실행
./scripts/install.sh

# 안드로이드: 빌드 + 단위 테스트 (--install 을 주면 adb로 연결된 폰에 설치)
./scripts/android-build.sh --install

# iOS: 시뮬레이터용 빌드. 실기 설치는 ios/ 에서 xcodegen generate 후 Xcode로 실행
./scripts/ios-build.sh
```

## 라이선스

[MIT](LICENSE)

Bullet Journal®은 Ryder Carroll의 상표입니다. 이 프로젝트는 불렛저널과 관련이 없습니다.
