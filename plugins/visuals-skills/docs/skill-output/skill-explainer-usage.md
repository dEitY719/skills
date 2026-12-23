# skill-explainer 사용 결과

> **한 줄 요약** — `skill-explainer`로 형제 스킬 `slides`를 설명해 PNG 2장(설명 장 · 전·후 예제 장)을 만든 기록입니다.

```
SKILL.md + 참조 md  ──▶  spec.json · 목업 2종 · spec-compare.json  ──▶  eli5-comment 스크립트  ──▶  PNG 2장
```

## 1. 요청

`/visuals:skill-explainer slides`에 해당하는 스킬 하나 모드입니다. Claude Code에서 에이전트가 `SKILL.md`를 읽고 1~5단계를 그대로 따랐습니다. 출력은 저장소 밖 임시 폴더(`<out>`)에 두었습니다.

## 2. 읽은 원문과 뽑은 값

| 값 | 무엇 | 출처 |
| --- | --- | --- |
| 1280×720 | 슬라이드 크기 | `skills/slides/SKILL.md` |
| 56–72px | 제목 글자 | `skills/slides/references/checklist.md` |
| 22–28px | 본문 글자 | `skills/slides/references/checklist.md` |
| 64–96px | 안쪽 여백 | `skills/slides/references/checklist.md` |
| ~40 words | 한 장의 본문 최대 분량 | `skills/slides/references/slide-curation.md` |

다섯 값 모두 렌더한 뒤 `grep -F`로 원문에서 다시 찾았습니다.

## 3. 실행한 명령

```bash
node "$_eli5/scripts/render_png.mjs" <out>/slides/mock.html <out>/slides/shots mock
python3 "$_eli5/scripts/build_sheets.py" <out>/slides/spec.json <out>/slides/explain.html
python3 "$_eli5/scripts/build_sheets.py" <out>/slides/spec-compare.json <out>/slides/compare.html
node "$_eli5/scripts/render_png.mjs" <out>/slides/explain.html <out>/slides slides
node "$_eli5/scripts/render_png.mjs" <out>/slides/compare.html <out>/slides slides
bash <out>/slides/check.sh <out>/slides/compare.html
```

## 4. 결과

| 파일 | 크기 | 무엇 |
| --- | --- | --- |
| `shots/mock-before.png` | 1280×720 | 규칙을 적용하지 않은 목업 |
| `shots/mock-after.png` | 1280×720 | 규칙을 적용한 목업 |
| `slides-explain.png` | 1200×1118 | 설명 장 |
| `slides-compare.png` | 1200×887 | 전·후 예제 장, 표지 A~E |

텍스트 검증은 `[OK] 문구와 이미지 2개 확인`으로 끝났습니다. 이 저장소에는 PNG 2장을 `skill-explainer-explain.png`, `skill-explainer-compare.png`라는 이름으로 복사했습니다.

![slides 스킬의 설명 장](./skill-explainer-explain.png)

![slides 스킬의 전·후 예제 장](./skill-explainer-compare.png)

## 5. 확인과 범위

- PNG 2장을 직접 열어 보았습니다. 첫 렌더에서 목업의 제목 "기다림이 절반이 됐다"가 본문의 9일 → 4일과 맞지 않아 "절반 아래로 줄었다"로 고치고 다시 만들었습니다. 상태 표시가 없는 순서 그림에 색 풀이 줄이 나오던 것도 `build_sheets.py`에서 고친 뒤 다시 만들었습니다. 리뷰에서 '후' 목업에 빠진 내용이 있다는 지적을 받아, 무엇을 어느 규칙 때문에 뺐는지 전·후 예제 장의 표지 C에 적고 제목과 부제도 고쳐 다시 만들었습니다.
- 전·후 예제 장의 도서실 이야기와 숫자는 지어낸 것입니다. `slides` 스킬을 실제로 돌린 결과가 아니며, 장에도 그렇게 적혀 있습니다.
- 플러그인 모드와 워커 병렬 분배는 이번 기록에서 실행하지 않았습니다.
