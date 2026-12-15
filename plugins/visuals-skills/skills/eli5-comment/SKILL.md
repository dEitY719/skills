---
name: eli5-comment
description: >-
  Explain a PR, issue, or parent issue as 1200px picture sheets (marked
  screenshots, before/after flows, checks, decisions) and post them as one
  GitHub comment. Use for /visuals:eli5-comment, "PR에 그림으로 쉽게 설명 달아줘".
  일반 HTML 시각화는 visuals:visualize.
disable-model-invocation: true
license: MIT
compatibility:
  network: required
metadata:
  author: junyung.ahn
  category: document-creation
---

# eli5-comment — PR·이슈를 한눈에 보이는 그림으로 설명해 코멘트로 남기기

대상은 PR 하나, 이슈 하나, 또는 여러 PR을 묶은 상위(mother) 이슈다. 목표는 **코멘트의 그림만 보고도** 리뷰어가 세 가지를 아는 것이다: 무엇이 생기거나 바뀌었나, 그게 화면·시스템의 어디인가, 무엇을 확인했고 리뷰 때 무엇을 정하면 되나. 읽는 사람은 같은 팀 개발자와 제품 책임자다. 개발 용어에 익숙하지 않을 수 있지만 어린아이는 아니므로 유치하게 쓰지 않는다.

## 꼭 지킬 세 가지

1. **화면이 바뀌면, 전·후 스크린샷에 바뀐 곳을 표시한다.** 새 화면이면 그 화면 한 장에 표시한다.
2. **백엔드 로직이 바뀌면, 처리 순서를 전·후 흐름 그림으로 그린다.** 새로·바뀜·없앤 단계를 색으로 나눈다.
3. **짧게, 비유 없이 쓴다.** 결론 한 문장에 항목마다 "무엇"·"왜" 한 줄씩만 쓴다. 비유 대신 실제로 일어나는 일을 쓰고, 어려운 말에는 한 줄 풀이를 붙인다.

화면과 백엔드가 둘 다 바뀌었으면 그림도 둘 다 넣는다. 그림 없이 글만 있는 설명은 이 스킬의 결과물이 아니다. 품질 기준은 [references/quality-bar.md](references/quality-bar.md)의 점검표와 예시 명세 `examples/backend-flow/spec.json`(PR 한 장, 처리 흐름) · `examples/parent-issue/spec.json`(상위 이슈, 층과 다음 할 일)이다. 만들기 전에 한 번 보고, 다 만든 뒤 나란히 놓고 비교한다.

## 스킬 폴더 찾기

스크립트는 이 스킬 폴더 안에 있고, 작업 디렉터리는 사용자의 대상 저장소다. 스크립트를 부르는 셸 호출마다 먼저 이 블록을 실행한다.

```sh
_skill=""
if [ -n "${HERMES_SKILL_DIR}" ]; then _skill="${HERMES_SKILL_DIR}"
elif [ -n "${CLAUDE_PLUGIN_ROOT:-}" ]; then _skill="$CLAUDE_PLUGIN_ROOT/skills/eli5-comment"
fi
[ -n "$_skill" ] && [ -f "$_skill/scripts/build_sheets.py" ] || { printf '[FAIL] skill dir unresolved — export HERMES_SKILL_DIR=<this skill dir> or CLAUDE_PLUGIN_ROOT=<plugin dir>\n' >&2; false; }
```

## 흐름: 1 재료 모으기 → 2 장 고르기 → 3 명세(JSON) 쓰기 → 4 그림 만들고 직접 보기 → 5 올리기(확인 후)

### 1. 재료부터 모은다

결과물이 자세한지는 문장 솜씨가 아니라 **재료**가 정한다. 그림부터 그리지 않는다.

- PR이면 `gh pr view <번호>` 본문(특히 검증 절), 바뀐 파일, diff를 읽는다. 스택 PR이면 순서와 `base`도 본다. 이슈면 본문·댓글·체크박스와 **연결된 PR들**을 읽고, 끝난 것과 남은 것을 가른다.
- 숫자(테스트 수, 통과 수, 건수)는 **이번에 실제로 돌려서 본 값**이나 **PR 본문 검증 절에 적힌 값**만 쓴다. 직접 돌리지 않은 값에는 출처를 붙인다(예: `5 · DB 테스트 (PR 본문)`). 둘 다 없으면 "측정 안 함"이라고 적는다.
- 화면이 바뀌었으면 **실제 앱 화면을 전·후 둘 다** 찍는다(로컬 가짜 데이터 환경 등). '전'은 `main`이나 PR 이전 커밋에서, '후'는 PR 브랜치에서 같은 데이터·같은 창 크기로 찍는다. 1280px 폭 PNG가 좋다. 표지를 놓을 요소의 위치(Playwright `locator.boundingBox()`의 `x`·`y`)도 같이 적어 둔다.
- 백엔드가 바뀌었으면 diff에서 **요청 하나가 거치는 단계**를 전·후로 적는다. 어떤 단계가 새로 생겼고, 바뀌었고, 없어졌는지와 그 이유(느림, 버그, 규칙 변경)를 같이 적는다.
- 확인할 수 없는 것(운영 DB, 접근 권한이 없는 외부 서비스 등)은 "확인하지 못한 것"으로 모아 둔다. 재료가 모자라면 지어내지 말고 사용자에게 묻는다.

### 2. 장을 고른다

장(sheet)은 1200px 폭 그림 한 장이고, 한 장은 한 질문에만 답한다.

| 대상              | 만들 장                                     | 각 장이 답하는 질문                                                                             |
| ----------------- | ------------------------------------------- | ----------------------------------------------------------------------------------------------- |
| PR 하나·이슈 하나 | `change` 1장                                | 무엇이 문제였고 무엇을 바꿨나(전→후), 화면·처리 흐름의 어디인가, 어떻게 확인했나                |
| 상위 이슈·PR 묶음 | `screen-map` · `layers` · `checks-next` 3장 | 무엇이 생기나(화면 지도) / PR이 어떻게 쌓였고 꼭 알 규칙은 / 무엇을 확인했고 다음에 무엇을 하나 |

- `change` 한 장 안에 넣는 그림: 화면이 바뀌었으면 `compare`(전·후 스크린샷), 새 화면이면 `image` + `markers`, 백엔드가 바뀌었으면 `flow`(처리 흐름 전·후). 둘 다면 둘 다. 새 화면이라 '전'이 없으면 전 칸 제목을 "전 — 무엇이 없었나"로, 넓은 화면의 여러 부분은 `thumbs`로 놓는다. 상위 이슈도 화면이 없으면 `screen-map`을 빼고 2장으로 한다.
- PR이 여러 개인 묶음이면 각 PR에 `change` 1장, 상위 이슈에 개요 장을 단다. 각 PR 코멘트에서 개요 코멘트로 링크한다. 표지의 PR 꼬리표(`refs`)는 묶음에서 "어느 PR이 만든 부분인지" 가를 때만 쓴다.

### 3. 명세(JSON)를 쓴다

필드는 [references/spec.md](references/spec.md)에 있다. 예시 명세를 복사해서 고치는 것이 가장 빠르다.

- **제목(`title`)은 결론 한 문장이다.** 기능 이름이 아니라 "무엇이 생기고 누구에게 무슨 차이인지"를 쓴다. 나쁜 예: `설정 탭 — 알림 · 편집 창`. 좋은 예: `팀 관리자가 알림 받을 일을 고르는 편집 창을 만들었습니다`.
- **짧게.** 표지·항목마다 "무엇" 한 줄 + "왜" 한 줄까지다. 더 할 말은 코멘트의 `<details>`로 보낸다. 비유는 쓰지 않는다.
- **어려운 말은 풀어 쓴다**(예: "403" 대신 "일반 팀원 저장 요청 → 서버가 거부"). 그대로 둬야 하는 말(`API`, 배치 등)은 장의 `terms`에 "말 — 한 줄 풀이"로 붙인다.
- "리뷰 때 정할 것"(`decide`, 노란 칸)에는 **결정할 내용과 그 이유**를 같이 쓴다. 확인하지 못한 것은 빼지 않고 빨간 칸(`unverified`)에 둔다. 둘을 섞지 않는다.
- 실존 인물의 이름·이메일·사번을 쓰지 않는다. 스크린샷도 예시 데이터 화면만 쓴다.
- **공개 저장소에는 비공개 화면·비공개 데이터·내부 URL을 올리지 않는다.** 그림 브랜치는 대상 저장소와 공개 범위가 같다. 공개 저장소면 누구나 본다.

### 4. 그림을 만들고 직접 본다

```bash
python3 "$_skill/scripts/build_sheets.py" <명세.json> <out>/sheets.html
node "$_skill/scripts/render_png.mjs" <out>/sheets.html <out> <접두어>   # 장마다 <접두어>-<id>.png
```

- `render_png.mjs`는 Node 18+와 `playwright`가 필요하다. 대상 저장소의 `node_modules`, `ELI5_PLAYWRIGHT_DIR`, 전역 설치 순으로 찾는다. 없으면 exit 3과 함께 설치 방법을 출력한다. 대상 저장소에 설치하지 말고 `npm install --prefix <임시 폴더> playwright` · `npx --prefix <임시 폴더> playwright install chromium` 뒤 `ELI5_PLAYWRIGHT_DIR=<임시 폴더>`로 다시 실행한다. 이미 있는 Chromium은 `ELI5_CHROME`에 준다.
- 출력은 대상 저장소 밖 임시 폴더에 둔다. 스크린샷 경로는 명세 파일 기준 상대 경로나 절대 경로다.
- **만든 PNG를 반드시 직접 열어 본다.** 점검표로 확인하고, 걸리는 것은 명세를 고쳐 다시 만든다. 그림을 읽을 수 없는 하네스면 시각 점검을 건너뛰었다고 말한다. 자주 고치는 것: 표지 위치(`x`·`y`), 너무 작은 스크린샷 글자(`crop_*`을 좁힘, 썸네일은 `w`를 줄임), 한 칸에 너무 많은 글.

### 5. 올린다 — 게시 전에 사용자에게 확인한다

그림 push와 코멘트 게시는 팀원이 보는 바깥 행동이다. 사용자가 이번 요청에서 "올려 줘"라고 분명히 하지 않았으면, 미리 보기를 보여 주고 확인을 받은 뒤 게시한다. 순서와 코멘트 본문 틀은 [references/publish.md](references/publish.md)를 읽고 따른다.

## 스크립트

`scripts/build_sheets.py`(명세 → HTML, 표준 라이브러리만) · `scripts/render_png.mjs`(HTML → 장마다 PNG) · `scripts/publish_assets.sh`(`pr-assets/*` 브랜치에 그림 커밋·push, 고정 주소 출력) · `scripts/comment.py`(숨은 표지로 코멘트 하나를 만들거나 고침, 기본은 미리 보기). 시험은 `tests/run-tests.sh`이고 실제 GitHub에 접속하지 않는다.

## Related Skills

`visuals:visualize` — 코멘트로 올리지 않는 일반 HTML 시각화(대시보드·인포그래픽·덱) · `visuals:excalidraw-diagram` — 고쳐 쓸 `.excalidraw` 다이어그램.

출처: junyung.ahn이 만든 스킬을 허락받아 이 저장소에 맞게 옮겼다(이름, 경로, 공개 저장소 규칙을 바꿈).
