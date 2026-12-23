# 명세(JSON) 형식

`build_sheets.py`가 읽는 형식이다. 처음이면 [../examples/backend-flow/spec.json](../examples/backend-flow/spec.json)(PR 한 장)이나 [../examples/parent-issue/spec.json](../examples/parent-issue/spec.json)(상위 이슈 개요)을 복사해 고친다.

## 목차

- [맨 위](#맨-위)
- [모든 장에 공통](#모든-장에-공통)
- [글자 꾸미기](#글자-꾸미기)
- [`change` — PR·이슈 하나](#change--pr이슈-하나)
  - [`compare` — 화면 전·후 스크린샷](#compare--화면-전후-스크린샷)
  - [`flow` — 백엔드 처리 흐름 전·후](#flow--백엔드-처리-흐름-전후)
- [`screen-map` — 화면 지도](#screen-map--화면-지도)
- [`layers` — PR이 쌓인 모양](#layers--pr이-쌓인-모양)
- [`checks-next` — 확인한 것과 다음 할 일](#checks-next--확인한-것과-다음-할-일)
- [표지 좌표 잡는 법](#표지-좌표-잡는-법)

## 맨 위

```json
{
  "title": "HTML 제목(브라우저 탭에만 보임)",
  "refs": { "order": ["101", "103", "102"] },
  "sheets": [{ "...": "장 하나" }]
}
```

- `refs.order` — 선택. 이슈 번호를 **머지 순서대로** 적으면, 장 안의 `refs`가 `①#103`처럼 "순서 동그라미 + 이슈 번호" 꼬리표로 나온다. 목록에 없는 번호는 `#번호`만 나오고, 숫자가 아닌 문자열은 그대로 나온다.

## 모든 장에 공통

| 필드    | 필수 | 뜻                                                                                             |
| ------- | ---- | ---------------------------------------------------------------------------------------------- |
| `id`    | 권장 | PNG 파일 이름에 쓰임(`<접두어>-<id>.png`). 영문·숫자·`-`·`_`만. 없으면 `sheet-1`…              |
| `kind`  | 예   | `change` · `screen-map` · `layers` · `checks-next`                                             |
| `tag`   |      | 왼쪽 위 파란 알약. 예: `이슈 #102 · PR #110`, `상위 이슈 #100 · 1/3 무엇이 생기나`               |
| `note`  |      | 오른쪽 위 회색 글. 읽는 법이나 상태. 예: `스택 3/4 · 1번부터 순서대로 머지`             |
| `title` | 예   | **결론 한 문장**. 34px 굵은 글씨                                                               |
| `sub`   |      | 제목 아래 한 줄. 이 장을 어떻게 읽는지                                                         |
| `terms` |      | 장 맨 아래 "이 그림에서 쓰는 말" 칸. `[{"t": "말", "d": "한 줄 풀이"}]`. 어려운 말이 남을 때만 |

## 글자 꾸미기

모든 글 필드는 HTML로 해석하지 않는다(이스케이프). 꾸밈은 두 가지만 된다.

- `**굵게**` → 굵은 글씨
- `` `코드` `` → 코드 글씨(명령·환경 변수·파일 이름)
- 줄바꿈 `\n` → 줄바꿈

## `change` — PR·이슈 하나

```json
{
  "id": "card",
  "kind": "change",
  "tag": "...",
  "note": "...",
  "title": "...",
  "sub": "...",
  "before": { "title": "전 — 무엇이 문제였나", "items": [{ "t": "한 줄", "d": "왜·어떻게(선택)" }] },
  "after": { "title": "후 — 무엇을 바꿨나", "items": [{ "t": "...", "d": "..." }] },
  "image": "shots/화면.png",
  "crop_left": 340,
  "crop_right": 940,
  "crop_top": 70,
  "crop_bottom": 830,
  "shot_width": 520,
  "markers": [{ "key": "A", "y": 120, "x": 920, "title": "...", "desc": "...", "refs": ["102"] }],
  "tiles": [{ "big": "19", "title": "화면 테스트 통과", "desc": "무엇을 포함했나" }],
  "unverified": { "title": "확인하지 못한 것", "items": ["..."] }
}
```

- `before`·`after` — 주황(전)·초록(후) 두 칸. 항목은 2~4개가 적당하다. 화면 변경이 없으면 이 둘이 장의 중심이다.
- `image` 이하 — 선택. 새로 생긴 화면 한 장에 표지를 찍을 때 쓴다. 왼쪽에 잘라 낸 화면, 오른쪽에 표지 설명이 나온다. 자르기·표지 필드는 `screen-map`과 같다.
- `compare` — 선택. 화면이 바뀐 PR이면 넣는다. 아래 절.
- `flow` — 선택. 백엔드 로직이 바뀐 PR이면 넣는다. 아래 절.
- `thumbs` — 선택. 작은 화면 여러 개(넓은 화면의 다른 부분, 관리자·팀원 시점 등). 필드는 `screen-map`의 `thumbs`와 같다(`thumbs_title` 포함).
- `decide` — 선택. 노란 "리뷰 때 정할 것" 칸. `{"title": "리뷰 때 정할 것", "items": [{"t": "정할 것", "d": "왜 정해야 하나"}]}`.
- 새 화면이라 '전'이 없으면 `before.title`을 `"전 — 무엇이 없었나"`로 쓴다.
- 장 안의 순서는 전·후 글 → `image` → `thumbs` → `compare` → `flow` → `tiles` → `decide` → `unverified`다.
- `tiles` — 초록 숫자 칸. `big`에는 실제로 잰 숫자(테스트 수 등)나 짧은 말을 쓴다. 3~5개.
- `unverified` — 빨간 칸. 확인하지 못한 것과 그 이유.

### `compare` — 화면 전·후 스크린샷

화면이 바뀐 PR에 쓴다. `change` 장 안에 넣는다.

```json
"compare": {
  "title": "화면에서 바뀐 곳",
  "before": { "image": "shots/before.png", "crop_left": 150, "crop_right": 770, "crop_top": 70, "crop_bottom": 330, "caption": "대시보드 위쪽 (예전)" },
  "after":  { "image": "shots/after.png",  "crop_left": 70,  "crop_right": 690, "crop_top": 70, "crop_bottom": 386, "caption": "대시보드 위쪽 (이번 PR)",
              "markers": [ { "key": "A", "y": 207, "x": 660 } ] },
  "notes": [ { "key": "A", "title": "새 안내 줄", "desc": "무엇이고 누르면 어떻게 되나" } ],
  "shot_width": 552
}
```

- 두 화면이 같은 비율로 보이도록 `crop_right - crop_left`를 같게 맞춘다. 원본 폭이 달라도(1440 · 1280) 같은 영역을 같은 크기로 볼 수 있다.
- **바뀐 곳 둘레만 남게 자른다.** 페이지 전체를 넣으면 552px로 줄어 글자가 안 읽힌다. 자른 폭이 620px 안팎이면 실제 크기에 가깝게 읽힌다.
- 표지는 바뀐 쪽(보통 `after`)에 찍고, 없어진 것이면 `before`에 찍는다. 설명은 `notes`에 쓴다(키를 맞춘다).

### `flow` — 백엔드 처리 흐름 전·후

백엔드 로직이 바뀐 PR에 쓴다. `change` 장 안에 넣는다.

```json
"flow": {
  "title": "주문 내보내기 처리 순서 — 전과 후",
  "lanes": [
    { "label": "전", "tone": "before", "steps": [
      { "t": "내보내기 요청" },
      { "t": "그 자리에서 주문 전체 읽기", "d": "요청이 끝날 때까지 연결을 붙잡음", "state": "removed", "key": "1" },
      { "t": "응답" } ] },
    { "label": "후", "tone": "after", "steps": [
      { "t": "내보내기 요청" },
      { "t": "작업 대기열에 넣기", "d": "같은 달 요청은 하나로", "state": "new", "key": "2" },
      { "t": "바로 '접수됨'으로 답함", "d": "파일은 뒤에서 만듦", "state": "changed", "key": "3", "via": "선택: 화살표 위 글" },
      { "t": "응답" } ] }
  ],
  "notes": [ { "key": "1", "title": "없앤 것: …", "desc": "왜 없앴나" } ]
}
```

- `lanes` — 줄. 보통 `전`(`tone: before`)과 `후`(`tone: after`) 두 줄이다. 새 기능이라 '전'이 없으면 `후` 한 줄만 둔다. 요청과 따로 도는 일(새벽 배치, 대기열 작업자 등)은 맨 아래에 세 번째 줄(`tone: plain`, 예: `label: "새벽"`)로 두고, 두 줄의 관계(배치가 저장한 값을 '후'가 읽음 등)는 `notes`에 쓴다.
- `steps` — 요청이 거치는 단계를 왼쪽에서 오른쪽으로. 한 줄에 3~5개가 읽기 좋다. 단계 이름은 함수 이름이 아니라 **하는 일**로 쓴다.
- `state` — `new`(초록, "새로") · `changed`(파랑, "바뀜") · `removed`(주황 점선, "없앰") · `same`(기본, 표시 없음). 모든 단계가 `same`이면 색 풀이 줄도 나오지 않는다.
- `key` — 단계 오른쪽 위 빨간 표지. 같은 키로 `notes`에 "무엇이 왜 바뀌었나"를 쓴다.
- `via` — 선택. 앞 단계에서 이 단계로 넘어가는 화살표 아래 짧은 글.

## `screen-map` — 화면 지도

```json
{
  "id": "overview-1",
  "kind": "screen-map",
  "tag": "...",
  "note": "...",
  "title": "...",
  "sub": "...",
  "image": "shots/첫탭.png",
  "crop_top": 60,
  "shot_width": 600,
  "box_height": 640,
  "markers": [{ "key": "A", "y": 110, "title": "...", "desc": "...", "refs": [104, 101] }],
  "hidden": { "text": "화면엔 안 보이지만 같이 들어가는 것 — ...", "refs": [102, 103] },
  "thumbs_title": "나머지 탭 3개",
  "thumbs": [{ "image": "shots/통계.png", "x": 84, "y": 362, "w": 560, "title": "...", "desc": "...", "refs": [103] }]
}
```

- `image` — 원본 스크린샷(PNG). `shot_width`(기본 600)px 폭으로 줄여 왼쪽에 둔다.
- `crop_left`·`crop_right`·`crop_top`·`crop_bottom` — 원본 픽셀 기준으로 보여 줄 범위. 상단 메뉴를 자르거나(`crop_top`) 대화상자만 확대할 때(`crop_left`·`crop_right`) 쓴다.
- `box_height` — 화면 칸 높이(px, 줄인 뒤 기준). 없으면 자른 범위 전체 높이.
- `markers` — 빨간 동그라미 표지와 오른쪽 설명. `y`(필수)·`x`(선택)는 **원본 픽셀 좌표**다. `x`가 없으면 화면 칸 오른쪽 끝에 붙는다. 표지는 4~6개가 적당하다.
- `hidden` — 선택. 화면에 안 보이는 변경(배치, 계측 등)을 회색 칸으로 알린다.
- `thumbs` — 선택. 아래에 나란히 놓는 다른 화면들. `x`·`y`는 보여 줄 왼쪽 위(원본 픽셀), `w`는 보여 줄 원본 폭이다. **`w`가 작을수록 확대된다.** 글자가 안 읽히면 `w`를 줄인다.

## `layers` — PR이 쌓인 모양

```json
{
  "id": "overview-2",
  "kind": "layers",
  "tag": "...",
  "note": "...",
  "title": "...",
  "sub": "...",
  "bands": [
    {
      "title": "바닥 · 기반",
      "note": "모든 PR이 이 규칙을 씀",
      "tone": "base",
      "rows": [{ "n": 1, "ids": ["이슈 #101", "PR #109"], "title": "...", "desc": "...", "where": "A" }]
    }
  ],
  "side": [
    { "title": "'스택 PR'이 뭐예요?", "callout": ["줄 1", "줄 2"] },
    { "title": "꼭 알아야 할 규칙 5가지", "rules": [{ "t": "...", "d": "..." }] }
  ]
}
```

- `bands` — 층. `tone`은 `base`(노랑) · `server`(파랑) · `web`(초록) · `other`(보라). 위에서 아래로 머지 순서대로 놓는다.
- `rows` — PR 한 줄. `n`은 머지 순서, `ids`는 작은 회색 두 줄, `where`는 오른쪽 작은 칸(화면 지도의 표지나 탭 이름, 화면이 없으면 `안 보임`).
- `side` — 선택. 오른쪽 상자들. `callout`(파란 글 상자, 줄 목록)과 `rules`(번호 붙은 규칙)를 쓸 수 있다.

## `checks-next` — 확인한 것과 다음 할 일

```json
{
  "id": "overview-3",
  "kind": "checks-next",
  "tag": "...",
  "note": "...",
  "title": "...",
  "tiles_title": "어떻게 확인했나",
  "tiles": [{ "big": "7584", "title": "...", "desc": "..." }],
  "steps_title": "내일 아침 순서",
  "steps": [{ "title": "리뷰 때 정할 4가지", "items": [{ "t": "...", "d": "..." }] }],
  "unverified": { "title": "아직 못 해 본 것", "items": ["..."] }
}
```

- `steps` — 번호 붙은 칸. 보통 3개(리뷰 때 정할 것 / 머지 방법 / 배포 때 챙길 것).

## 표지 좌표 잡는 법

- 스크린샷을 Playwright로 찍는다면, 같은 페이지에서 표지를 둘 요소의 `boundingBox()`를 같이 출력한다. 표지의 `y`는 `box.y + box.height / 2` 정도다.
- 좌표를 모르면 대충 넣고 그림을 만든 뒤 직접 보고 고친다. 표지가 위·아래로 어긋나면 `y`를, 좌우가 어긋나면 `x`를 옮긴다.