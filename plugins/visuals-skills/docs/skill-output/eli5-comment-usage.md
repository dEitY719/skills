# eli5-comment 사용 결과

> **한 줄 요약** — `eli5-comment` 스킬은 PR·이슈 설명을 **명세(JSON)로 받아 1200px 그림 장(PNG)** 으로 만들고, 사용자가 확인한 뒤에만 GitHub 코멘트 하나로 올립니다.

```
명세 (spec.json)  ──▶  build_sheets.py  ──▶  sheets.html  ──▶  render_png.mjs  ──▶  장마다 PNG
```

## 1. 실행한 명령

스킬에 들어 있는 예시 명세 두 개로 4단계(그림 만들기)를 그대로 실행했습니다. 두 명세 모두 가짜 쇼핑몰의 주문 내보내기를 지어낸 예시 데이터입니다. 출력은 저장소 밖 임시 폴더(`<out>`)에 두었고, playwright는 임시 폴더에 설치해 `ELI5_PLAYWRIGHT_DIR`로 알려 주었습니다.

```bash
python3 "$_skill/scripts/build_sheets.py" "$_skill/examples/backend-flow/spec.json" <out>/backend-flow/sheets.html
ELI5_PLAYWRIGHT_DIR=<임시 폴더> node "$_skill/scripts/render_png.mjs" <out>/backend-flow/sheets.html <out>/backend-flow backend-flow

python3 "$_skill/scripts/build_sheets.py" "$_skill/examples/parent-issue/spec.json" <out>/parent-issue/sheets.html
ELI5_PLAYWRIGHT_DIR=<임시 폴더> node "$_skill/scripts/render_png.mjs" <out>/parent-issue/sheets.html <out>/parent-issue parent-issue
```

## 2. 입력 (명세)

- **`examples/backend-flow/spec.json`** — 백엔드만 바뀐 PR 한 장(`change`). 전·후 항목, 처리 흐름 세 줄(전 · 후 · 뒤에서), 번호 표지 4개, 숫자 칸 2개, 리뷰 때 정할 것 1개, 확인하지 못한 것 2개, 용어 풀이 2개.
- **`examples/parent-issue/spec.json`** — PR 4개를 묶은 상위 이슈 개요 2장(`layers` · `checks-next`). 화면이 없는 예시라 `screen-map`은 뺐습니다.

## 3. 결과 (그림 장)

두 명령 모두 exit 0으로 끝났고, 장마다 PNG 하나가 만들어졌습니다.

| 파일 | 크기 | 무엇 |
| --- | --- | --- |
| `backend-flow-card.png` | 1200×1409 | "주문 내보내기가 요청을 기다리게 하지 않고, 파일이 준비되면 알려 주도록 바꿨습니다" |
| `parent-issue-overview-1.png` | 1200×628 | PR 4개가 바닥 · 서버 · 화면 층으로 쌓인 순서와 꼭 알아야 할 규칙 2가지 |
| `parent-issue-overview-2.png` | 1200×713 | 확인한 것, 다음 순서(정할 것 · 머지 방법 · 배포 때 챙길 것), 아직 못 해 본 것 |

PR 한 장짜리 결과는 이렇습니다.

![backend-flow 예시의 change 장](./eli5-comment-card.png)

- 만든 PNG는 직접 열어 [quality-bar.md](../../skills/eli5-comment/references/quality-bar.md) 점검표로 확인했습니다. 그림 안의 숫자(12, 38 등)는 예시 명세에 "예시 값"으로 표시된 값 그대로입니다.
- 5단계(그림 push와 코멘트 게시)는 실제 GitHub 저장소와 사용자 확인이 필요해 이번 기록에서는 실행하지 않았습니다. `scripts/comment.py`는 `--post` 없이 미리 보기만 하는 것이 기본입니다.

> PR 설명을 글 대신 그림 몇 장으로 바꾸고, 올리기 전에 반드시 사용자에게 보여 주는 것이 `eli5-comment` 스킬의 역할입니다.
