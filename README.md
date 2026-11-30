# 1호선 생존기

수도권 전철 1호선을 타고 **제한시간 안에 목적지까지** 살아서 도착하는 2D 도트 게임입니다.
복잡한 행선지(인천행, 천안행, 신창행, 서동탄행, 광명셔틀…)와 급행·완행 구분, 그리고 차 안의 각종 빌런을 이겨내야 합니다.

- 엔진: **Godot 4.4** (GDScript, GL Compatibility 렌더러)
- 해상도: 640×360 내부 해상도를 정수배로 확대 (1280×720 창)
- 폰트: [갈무리(Galmuri11)](https://github.com/quiple/galmuri), SIL OFL 1.1 (`assets/fonts/Galmuri-OFL.txt`)

| 승강장 | 차내 |
|---|---|
| ![승강장](docs/screenshots/platform.png) | ![차내](docs/screenshots/train.png) |

> 현재 그래픽은 모두 **임시 도형**(코드로 그린 사각형)입니다. 도트 그림이 준비되면 교체합니다.

## 다운로드 (플레이어용)

[**Releases 페이지**](https://github.com/Nevery0506/Line1/releases/latest)에서 받습니다.

- `Line1_vX.Y.Z_Setup.exe`: 설치 프로그램 (추천). 바탕화면 바로가기를 만들고 **자동 업데이트**를 지원합니다.
  일반 PC(x64)와 ARM 노트북(Snapdragon 등 ARM64)을 자동으로 구분해 맞는 버전을 설치합니다.
- `Line1_vX.Y.Z_Windows_x64_Portable.zip` / `..._Windows_ARM64_Portable.zip`: 설치 없이 실행하는 압축판. 새 버전이 나오면 다운로드 페이지로 안내만 합니다.

그래픽은 Windows에서 DirectX 11 기반(ANGLE)으로 그려서, OpenGL 드라이버가 없는 ARM 노트북에서도 동작합니다.

> 처음 실행할 때 "Windows의 PC 보호" 창이 뜨면 **추가 정보 → 실행**을 누르세요.
> 코드 서명 인증서가 없는 개인 제작 프로그램이라 뜨는 경고입니다.

게임을 켤 때 새 버전이 있으면 업데이트 여부를 묻습니다.
**업데이트**를 누르면 설치 파일을 받아 SHA-256으로 검증한 뒤 자동으로 설치하고, 게임이 다시 실행됩니다.

## 개발용 실행

1. [Godot 4.4](https://godotengine.org/download)를 설치합니다 (.NET 버전 아님, 표준 버전).
2. Godot에서 `project.godot`을 열고 **F5**를 누릅니다.

조작 (버튼을 클릭해도 됩니다):

| 키 | 동작 |
|---|---|
| **E** | 탑승 / 하차 (열차가 서 있을 때) |
| **R** | 두 번째 열차에 탑승 (급행·완행이 동시에 서 있을 때) |
| **Q** | 건너편 승강장으로 (게임 시간 1분) |
| **Space** | 배속. 열차가 들어오면 자동으로 풀립니다 |
| **Tab** | 알림 기록 |
| **1~9** | 빌런 이벤트 선택지. 이벤트 중에는 시간이 멈춥니다 |

화면 구성: 위에서부터 상태줄(출발→도착, 시계, 남은 시간, 멘탈) · 열차 위치 정보(탑승 중에만: 내 진행 방향 앞 5역, 같은 방향 완행·급행) · 장면(승강장/차내, 아래 LED 안내방송) · LED 콘솔(승강장 전광판 또는 다음 정차역 │ 행동 버튼).

## 테스트

```bash
godot --headless --path . --import                     # 처음 한 번 (클래스 등록)
godot --headless --path . -s res://tests/test_runner.gd
```

노선 데이터 검증, 급행 정차 패턴, 스케줄, 지연 처리, 빌런 데이터를 확인합니다.
또 **자동 플레이어가 모든 미션을 제한시간 안에 깰 수 있는지**도 확인합니다.
데이터를 고친 뒤에는 꼭 돌려 보세요.

## 새 버전 배포하기 (개발자용)

1. `project.godot`의 `config/version`을 올립니다 (예: `"0.2.0"`).
2. `RELEASE_NOTES.md`에 업데이트 내용을 적습니다. **이 내용이 게임 안 업데이트 창에 그대로 표시**됩니다.
3. 커밋해서 기본 브랜치에 푸시합니다.
4. GitHub Actions(`.github/workflows/release.yml`)가 자동으로 다음을 수행합니다.
   테스트 → Windows 내보내기 → 설치 프로그램 생성(Inno Setup) → 압축판, `SHA256SUMS.txt` 생성 → 태그(`v0.2.0`)와 Release 생성.
   진행 상황은 저장소의 **Actions** 탭에서 볼 수 있습니다. 10분 안팎 걸립니다.

버전 태그를 직접 푸시해도 됩니다: `git tag -a v0.2.0 -m "업데이트 내용" && git push origin v0.2.0`

참고:
- 버전은 `주.부.수` 형식이어야 합니다(예: `0.2.0`). 이미 배포된 버전이면 아무 일도 일어나지 않습니다.
- 테스트가 하나라도 실패하면 배포가 중단됩니다.
- 자동 업데이트를 끄려면(예: 스팀판) `project.godot`의 `line1/updater/enabled`를 `false`로 바꿉니다.
- `installer/line1.iss`의 `AppId`는 절대 바꾸지 마세요. 바꾸면 기존 설치본이 업데이트되지 않고 따로 설치됩니다.

## 폴더 구조

```
data/                    ← 게임 내용은 전부 여기 JSON으로 (코드 수정 없이 편집)
  stations.json          역 목록, 구간(chain)과 역간 주행시간, 방면 이름
  services.json          운행계통: 완행/급행, 경로, 정차역, 배차간격, 행선지 표시
  missions.json          미션: 출발역, 도착역, 시작 시각, 제한시간
  villains.json          차내 빌런/돌발 이벤트와 선택지
scripts/
  sim/                   ← 게임 규칙 (화면과 무관, 헤드리스 테스트 가능)
    rail_network.gd      노선망 로딩, 경로 탐색, 방면 표시
    service_pattern.gd   운행계통 1개
    train.gd             열차 1편성 (역별 도착/출발 시각, 지연)
    train_scheduler.gd   열차 생성, 시간 진행에 따른 도착/출발 신호, 전광판 조회
    route_planner.gd     시간표 기반 최단 도착 경로 (미션 검증, 힌트용)
    villain_director.gd  빌런 이벤트 추첨과 결과 계산 (차내/승강장)
    crowd_model.gd       시간대·역별 혼잡도
    game_session.gd      미션 한 판: 플레이어 상태, 탑승/하차/환승, 안내방송, 승패
    game_clock.gd        게임 시각 (실제 1초 = 게임 6초, 빨리 감기 30초)
  autoload/game.gd       전역 싱글턴: 데이터 로딩, 현재 세션
  autoload/updater.gd    자동 업데이트: 새 버전 확인, 다운로드, 검증, 설치 실행
  update/update_info.gd  릴리스 정보 해석, 버전 비교, 체크섬 조회
  ui/                    ← 화면
    main.gd              플레이 화면 (HUD, 버튼, 이벤트 팝업, 결과)
    platform_view.gd     승강장 + 역명판 (임시 도형)
    train_view.gd        차량 내부 + 차내 노선도 (임시 도형)
    led_board.gd         승강장 열차 도착 안내 전광판 (LED 도트 효과)
    led_ticker.gd        흐르는 안내방송 자막 (LED)
    led_style.gd         LED 색상과 도트 마스크
    line_map.gd          화면 위 열차 위치 정보 (내 진행 방향: 뒤 2역 + 앞 5역, 같은 방향 완행·급행)
    people/person.gd     승객 한 명 (임시 도트, 정수 배율)
    people/crowd.gd      승객 무리: 대기, 탑승, 하차, 걸어 다니기
scenes/                  title.tscn (미션 선택), main.tscn (플레이)
assets/                  폰트, UI 테마
tests/test_runner.gd     헤드리스 테스트
installer/               Inno Setup 설치 프로그램 스크립트
.github/workflows/       ci.yml(푸시마다 테스트), release.yml(태그 → 배포)
export_presets.cfg       Godot Windows 내보내기 설정
```

설계 원칙: **`scripts/sim`은 화면을 전혀 모릅니다.** UI는 `GameSession`의 신호(`announcement`, `state_changed`, `event_started` 등)를 받아서 그리기만 합니다.
그래서 도트 그래픽을 바꾸거나 화면 구성을 갈아엎어도 게임 규칙은 그대로 유지됩니다.

## 현재 구현된 구간

- 서울역 ~ 구로 (공용 구간)
- 경인선 구로 ~ 인천
- 경부선 구로 ~ 수원 (행선지는 천안·신창·병점·서동탄으로 표시)
- 광명셔틀 (영등포 ~ 광명)

운행계통: 인천 완행, 경부 완행, 구로행, **동인천 급행**(용산 출발), **천안 급행**, 광명셔틀

### ⚠ 데이터 정확도

역 순서는 실제 노선 기준입니다. 하지만 **주행시간, 배차간격, 급행 정차역은 게임용 근사치**입니다.
"실제와 최대한 비슷하게"가 목표이므로, 코레일 시간표와 현장 확인을 거쳐 `data/*.json`을 보정해야 합니다.
특히 급행 정차역(`services.json`의 `stops`)은 개편이 잦으니 우선 확인하세요.

## 그래픽 교체 가이드 (도트 작업)

1. Aseprite 등으로 그린 PNG를 `assets/sprites/`에 넣습니다. 픽셀이 흐려지지 않도록 프로젝트 기본 텍스처 필터는 이미 Nearest로 설정되어 있습니다.
2. `platform_view.gd`나 `train_view.gd`의 `_draw()`에 있는 도형 코드를 `TextureRect`나 `Sprite2D` 노드로 바꿉니다.
   - 역마다 바뀌는 것: 역명판 글자, 벽 색 → 데이터(`stations.json`)에 필드를 추가해서 읽으면 됩니다.
   - 역 형태(지하역, 지상 섬식, 고가역…) → 템플릿 씬 몇 개를 만들고 `stations.json`에 `"template": "underground"` 같은 필드를 추가하는 방식을 권장합니다.
3. 한글 가독성: 갈무리11은 **12px의 정수배**(12, 24, 36)로 쓸 때 가장 선명합니다.
4. 로고와 CI는 쓰지 않습니다. 노선 색(1호선 남색 `#0052A4`)과 배치는 재현해도 됩니다.

## 다음 단계 후보

- [ ] 실제 시간표 기반으로 데이터 보정, 구간 확장 (청량리·광운대·소요산·연천 방면, 천안·신창, 서동탄, 병점)
- [ ] 같은 역 안에서도 승강장 분리 (용산·영등포·구로의 급행/완행 승강장)
- [ ] 혼잡도 시스템 (출근 시간 탑승 실패, 좌석 착석 미니게임, 노약자석 패널티)
- [ ] 행선지 변경, 운행 중단 같은 돌발 운행 이벤트
- [ ] `RoutePlanner`를 활용한 힌트 기능과 별점(최적 경로 대비 도착 시간)
- [ ] 도트 그래픽 교체: 역명판, 전광판, 차량 외관·내부, 승객 스프라이트
- [ ] 효과음 (출입문 차임, 열차 진입음). 안내방송은 자막으로 처리
