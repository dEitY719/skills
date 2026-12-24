# 5. 올리기 — 그림 push와 코멘트 게시

게시 전에 사용자에게 확인한다(SKILL.md 5단계). 아래 명령은 SKILL.md의 "스킬 폴더 찾기" 블록으로 `$_skill`을 정한 같은 셸에서 실행한다. 대상 저장소 루트가 작업 디렉터리다.

1. **그림 올리기** — 코드 브랜치와 섞이지 않는 그림 전용 브랜치에 올린다. 이름은 기능(스택) 하나에 하나, `pr-assets/<기능 이름>`과 폴더 `<기능 이름>`이다(예: `pr-assets/order-export` · `order-export`). 스크립트는 `pr-assets/`로 시작하지 않는 브랜치 이름을 거부한다. 이미 있으면 그 위에 쌓는다. 작업 트리와 현재 브랜치는 건드리지 않는다. `--dry-run`은 push 없이 로컬에 연결되지 않은 커밋만 만든다(나중에 git이 지운다).

   ```bash
   bash "$_skill/scripts/publish_assets.sh" pr-assets/<주제> <주제> <out>/*.png
   ```

   출력되는 주소(`…/blob/<커밋>/…?raw=true`)는 커밋에 고정되어 있어서, 나중에 다시 올려도 이미 단 코멘트의 그림은 바뀌지 않는다. 비공개 저장소의 그림은 저장소 권한이 있는 사람에게만 보이고, 공개 저장소의 그림은 누구나 본다. 공개 저장소에 비공개 화면·데이터를 올리지 않는다. 대상 저장소의 pre-push 훅은 작업 트리 전체를 검사하는 것이라 코드가 없는 그림 커밋에는 맞지 않으므로 `--no-verify`로 건너뛴다.

   **그림 브랜치를 main에 남기기** — `pr-assets/*` 브랜치를 지워도 그림 주소가 살아 있게 하려면 PR로 `main`에 병합한다. 그림 브랜치는 부모 없는 커밋이라 그냥은 GitHub이 PR을 거부하므로(`no history in common with main`) 스크립트를 쓴다. 공통 이력 만들기 → PR 생성 → merge commit 병합 → 조상·blob 검증을 한 번에 하고, 도중에 멈췄으면 같은 명령으로 이어서 한다. 전체 클론과 git 2.38 이상이 필요하다. `main`에 병합하는 일이므로 사용자가 병합까지 승인했을 때만 실행한다. `visuals:skill-explainer`의 플러그인 모드가 이 방식을 쓴다.

   ```bash
   bash "$_skill/scripts/publish_assets.sh" pr-assets/<주제> <폴더> <out>/*.png > <out>/urls.txt   # 파이프(tee·head)로 받으면 목록이 잘릴 수 있다
   bash "$_skill/scripts/merge_assets.sh" pr-assets/<주제> <그림 수> <out>/urls.txt
   ```

   **in-repo 모드** — 그림을 PR 브랜치 안 `docs/pr-assets/`에 커밋한다. 그림이 PR과 함께 base에 머지되므로, 머지 뒤 PR 브랜치와 워크트리를 지워도 그림이 남는다. `gh-flow:wave`가 PR마다 쓰는 방식이다. 이름은 PR마다 유일하게 `pr<PR>-card.png`로 한다(rebase 충돌 없음). PR 브랜치를 체크아웃한 작업 트리에서 실행한다. 분리된 HEAD와 `main`·`master`는 거부하고, 그 경로만 커밋하며(스테이징된 다른 변경은 섞지 않는다), 코드 브랜치이므로 pre-push 훅을 건너뛰지 않는다. 내용이 같으면 새 커밋 없이 HEAD를 쓰고 push만 다시 한다(재개).

   ```bash
   bash "$_skill/scripts/publish_assets.sh" --in-repo docs/pr-assets <out>/pr<PR>-card.png
   ```

   출력 주소는 push한 PR head 커밋에 고정된다. rebase 머지는 그 커밋을 base에 남기지 않으므로, **머지한 뒤 주소를 머지 커밋으로 옮긴다**(아래 6).

2. **코멘트 본문 쓰기** — 그림이 맨 위, 자세한 글은 접어 둔다.

   PR 한 장:

   ```markdown
   ## 쉽게 보는 변경 — #<이슈> <결론 한 문장>

   <img src="<그림 주소>" alt="<그림이 말하는 것 한 줄>" width="960">

   PR #<번호> · <스택이면 "스택 N/M · 1번부터 순서대로 머지"> · [전체 개요](<개요 코멘트 주소>)

   <details><summary><b>자세히 보기 — 전·후 · 바꾼 것 · 확인한 것 · 한계</b></summary>

   (무엇이 문제였나 → 무엇을 바꿨나 → 어떻게 확인했나 → 한계·남은 일 → 확인하지 못한 것)

   </details>
   ```

   상위 이슈 개요: 첫 줄에 "그림 N장만 보면 됩니다"와 표지·번호 읽는 법을 쓰고, 장마다 `### 1. <장 제목>` 아래에 그림을 하나씩 둔다. PR 목록 표와 글로 쓴 안내는 그 아래 `<details>`로 접는다.

3. **게시** — 먼저 `--post` 없이 실행해 할 일과 본문을 보고, 확인되면 `--post`를 붙인다. 같은 `--key`로 다시 실행하면 새 코멘트를 달지 않고 그 코멘트를 고친다. 본문 그림이 커밋 고정 주소가 아니거나 저장소에 없으면 미리 보기에서도 멈춘다.

   ```bash
   python3 "$_skill/scripts/comment.py" --number <PR·이슈 번호> --key <card|overview> --body-file <out>/body.md
   python3 "$_skill/scripts/comment.py" --number <PR·이슈 번호> --key <card|overview> --body-file <out>/body.md --post
   ```

4. 가능하면 브라우저에서 게시한 코멘트의 그림이 보이는지 확인한다. 못 봤으면 못 봤다고 말한다.

5. **무인 실행** — 호출자가 "올려 줘"를 넘기면(예: `gh-flow:wave` 워커) 확인 없이 게시한다. 이때 앱을 띄우지 않으므로 스크린샷 장(`compare`·`image`·`markers`)은 만들지 않고 `before`·`after`·`flow`·`tiles`·`unverified`만 쓴다. 화면이 바뀐 PR이면 `unverified`에 `화면 미촬영`을 적는다.

6. **머지 후 주소 고정(`--repin`)** — in-repo 모드로 올린 그림의 주소를 머지 커밋으로 옮긴다. 같은 `--key` 코멘트를 읽어 고정 주소의 SHA 부분만 바꾸고, 새 SHA에 그 경로가 있는지 먼저 확인한다(없으면 멈춘다). 본문은 다시 쓰지 않는다. `--body-file`과 함께 쓸 수 없다.

   ```bash
   python3 "$_skill/scripts/comment.py" --number <PR> --key card --repin <mergeCommit SHA>          # 미리 보기
   python3 "$_skill/scripts/comment.py" --number <PR> --key card --repin <mergeCommit SHA> --post
   ```

## 결과 보고

마지막 답은 아래 셋 중 하나로 한다. `visual_check`는 4단계에서 PNG를 직접 열어 본 여부다.

미리 보기(게시 안 함):

```
[OK] preview, 게시 안 함
sheets=2 visual_check=done out=<out>
next: "올려 줘"라고 답하면 그림을 push하고 코멘트를 게시한다(comment.py --post).
```

게시 완료:

```
[OK] posted
comment=<코멘트 주소> sheets=2 visual_check=done
next: 고치려면 명세를 수정하고 4·5단계를 같은 --key로 다시 실행한다. 새 코멘트는 생기지 않는다.
```

실패:

```
[FAIL] step=<1-5> reason=<에러 한 줄>
next: <고칠 것 또는 다시 실행할 명령>
```
