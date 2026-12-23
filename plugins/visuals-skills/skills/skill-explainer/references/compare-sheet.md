# 전·후 예제 장 — 목업과 `spec-compare.json`

같은 화면을 두 벌 만든다. 하나는 대상 스킬의 규칙을 적용하지 않은 것(전), 하나는 적용한 것(후)이다. 실제 스킬을 돌린 결과가 아니라 규칙을 보여 주려고 만든 목업이므로 장에 그렇게 적는다.

## 1. 목업 설계

- **내용은 같게, 규칙만 다르게.** 두 화면이 담은 사실과 데이터는 같다. 달라진 곳은 모두 원문의 규칙 하나로 설명된다.
- **규칙이 내용을 줄이면 그렇다고 밝힌다.** 요약·선별·분량 제한처럼 글을 빼는 규칙이면 '후'에서 빠진 것이 생긴다. 무엇을 어느 규칙 때문에 뺐는지 그 표지의 `notes`에 적는다. 남긴 사실과 숫자는 바꾸지 않는다.
- 바뀐 곳은 3~5개다. 하나마다 표지 A~E 하나와 원문 규칙 하나를 짝짓는다.
- '전'을 일부러 우습게 만들지 않는다. 규칙을 모르는 사람이 흔히 만드는 모습이면 된다.
- 회사·사람·데이터는 지어낸 것을 쓴다. 실명·실제 화면은 쓰지 않는다.
- 결과물이 화면이 아닌 스킬(문서, 터미널 출력, 커밋 메시지)이면 그 글이나 출력을 화면처럼 그린다.

## 2. 같은 크기로 찍기

`render_png.mjs`는 `.sheet` 요소마다 PNG를 하나씩 찍는다. 목업 두 벌을 한 HTML에 `class="sheet"`로 넣고 크기를 한 규칙으로 고정하면, 스크린샷 스크립트를 따로 쓰지 않아도 같은 크기가 나온다. `<out>/<skill>/mock.html`로 저장한다.

```html
<!DOCTYPE html>
<html lang="ko">
<head>
<meta charset="utf-8">
<style>
* { box-sizing: border-box; margin: 0; }
/* 두 화면의 크기는 여기 한 곳에서만 정한다 */
.sheet { position: relative; width: 620px; height: 400px; overflow: hidden; background: #fff; font-family: "Noto Sans KR", sans-serif; }
#before { padding: 12px; }
#after { padding: 32px; }
</style>
</head>
<body>
<div class="sheet" id="before">규칙을 적용하지 않은 화면</div>
<div class="sheet" id="after">규칙을 적용한 화면</div>
</body>
</html>
```

```bash
node "$_eli5/scripts/render_png.mjs" <out>/<skill>/mock.html <out>/<skill>/shots mock   # mock-before.png, mock-after.png
```

출력의 두 크기(`620x400`)가 같은지 본다. 폭 620px 안팎이 장 안에서 실제 크기에 가깝게 읽힌다. 더 넓은 화면이면 글자가 그만큼 작아진다. 규칙이 큰 화면의 크기 자체를 정하는 스킬(예: 1280×720 슬라이드)만 그 크기로 만들고, 이때는 '후'의 글자가 장 안에서 읽히는지 PNG를 열어 확인한다.

## 3. 명세

설명은 마커가 아니라 `compare.notes`에 쓴다. 표지 좌표는 PNG의 왼쪽 위에서 잰 픽셀이다. 글자를 가리지 않게 빈 곳에 두고, 렌더한 뒤 보고 옮긴다. 바뀐 결과가 보이는 '후'에 찍고, 없어진 것만 '전'에 찍는다.

```json
{
  "title": "<skill> 전·후 예제 장",
  "sheets": [
    {
      "id": "compare",
      "kind": "change",
      "tag": "전·후 예제 · <plugin>:<skill>",
      "note": "규칙 출처: <SKILL.md와 참조 파일>",
      "title": "<규칙을 적용하면 화면이 어떻게 달라지는지, 결론 한 문장>",
      "sub": "**가상 예제 — 실제 스킬 실행 결과가 아님** · 같은 내용의 목업 두 벌에 규칙만 다르게 적용했습니다",
      "compare": {
        "title": "<어떤 화면인가>",
        "before": { "image": "shots/mock-before.png", "caption": "규칙 미적용 (목업)" },
        "after": {
          "image": "shots/mock-after.png",
          "caption": "규칙 적용 (목업)",
          "markers": [{ "key": "A", "y": 60, "x": 580 }, { "key": "B", "y": 200, "x": 580 }]
        },
        "notes": [
          { "key": "A", "title": "<바뀐 곳>", "desc": "<원문 규칙과 값> (<출처 파일>)" },
          { "key": "B", "title": "<바뀐 곳>", "desc": "<원문 규칙과 값> (<출처 파일>)" }
        ]
      }
    }
  ]
}
```

## 4. 텍스트 검증

가상 예제 문구가 한 번 이상, 삽입 이미지가 정확히 2개인지 본다. `<out>/<skill>/check.sh`로 저장해 `bash <out>/<skill>/check.sh <out>/<skill>/compare.html`로 돌린다. 작업 디렉터리는 사용자의 저장소이므로 거기에는 저장하지 않는다.

```sh
html=$1
grep -qF '가상 예제 — 실제 스킬 실행 결과가 아님' "$html" || { echo '[FAIL] 가상 예제 문구 없음'; exit 1; }
n=$(grep -oF 'data:image/png;base64,' "$html" | wc -l)
[ "$n" -eq 2 ] || { echo "[FAIL] 삽입 이미지 ${n}개 (2개여야 함)"; exit 1; }
echo '[OK] 문구와 이미지 2개 확인'
```

표지마다 `notes`의 제목이 HTML에 있는지도 `grep -F`로 확인한다. 백틱과 `**`는 태그로, `&`·`<`·`>`·따옴표는 HTML 기호로 바뀌어 들어가므로, 제목에 이런 글자가 있으면 그 글자가 없는 부분만 찾는다.

## 알려진 함정

1. **`compare`의 마커는 `{key, y, x}`만 받는다.** 마커에 `title`이나 `desc`를 넣으면 오류 없이 무시되고 표지만 남는다. 설명은 `compare.notes`에 같은 `key`로 넣는다.
2. **playwright를 import하는 스크립트를 직접 쓴다면 playwright를 설치한 폴더 안에 두고 실행한다.** Node는 모듈을 작업 디렉터리가 아니라 스크립트 파일의 위치에서 찾는다. 다른 폴더에 두면 `ERR_MODULE_NOT_FOUND`가 난다. 2절의 방법은 `render_png.mjs`가 모듈을 찾아 주므로 해당하지 않는다. 직접 쓰는 경우는 클릭·호버 뒤의 상태를 찍어야 할 때뿐이다.
3. **전·후 스크린샷의 clip 폭·높이는 상수로 고정한다.** 요소 크기를 재서 자르면 두 장의 크기가 달라져 나란히 놓았을 때 비율이 어긋난다.

   ```js
   const CLIP = { x: 0, y: 0, width: 620, height: 400 }; // 전·후가 같이 쓴다
   await page.screenshot({ path: out, clip: CLIP });
   ```
