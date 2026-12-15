# 예시 명세

모두 지어낸 가짜 데이터(가짜 쇼핑몰의 주문 내보내기)다. 스크린샷이 없어도 그림이 만들어진다.

| 폴더            | 무엇                                                   |
| --------------- | ------------------------------------------------------ |
| `backend-flow/` | 백엔드 로직이 바뀐 PR 한 장(`change` + `flow`)         |
| `parent-issue/` | 상위 이슈 개요 2장(`layers` · `checks-next`, 화면 없음) |

다시 만들어 보려면 SKILL.md의 "스킬 폴더 찾기" 블록으로 `$_skill`을 정한 셸에서 실행한다. `<out>`은 저장소 밖 임시 폴더로 한다.

```bash
python3 "$_skill/scripts/build_sheets.py" "$_skill/examples/backend-flow/spec.json" <out>/sheets.html
node "$_skill/scripts/render_png.mjs" <out>/sheets.html <out> backend-flow
```
