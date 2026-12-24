# 게시 파이프라인 — 플러그인 모드의 6단계

플러그인 모드에서 만든 PNG 2N장(N = 스킬 수)을 미러 저장소에 영구 보관하고, 모노레포의 정리 이슈에 스킬마다 코멘트로 단다. 저장소·브랜치·병합 방법은 여기 적힌 대로 하고 다시 정하지 않는다.

스크립트는 모두 `eli5-comment`의 것이다. SKILL.md의 "스크립트 찾기" 블록으로 `$_eli5`를 정한 같은 셸에서 실행한다. 그 경로와 `<out>`은 절대 경로여야 한다(아래에서 작업 폴더를 옮긴다).

## 저장소 선택 규칙

| 산출물 | 저장소 | 이유 |
|---|---|---|
| PNG | 카탈로그 플러그인과 같은 이름의 **미러 저장소** | 모노레포는 여러 플러그인을 관리하는 상위 저장소라 한 플러그인의 그림을 둘 곳이 아니다 |
| 정리 이슈·코멘트 | **모노레포**(카탈로그를 관리하는 저장소) | 카탈로그 관리와 이슈가 모노레포에 모인다 |

미러 이름은 모노레포의 `plugins/<repo>/` 폴더 이름이다(예: `plugins/financial-skills/` → `financial-skills`). 매니페스트의 `name`(`financial`)이 아니다. 호스트와 소유자는 모노레포의 원격 주소에서 읽는다.

모노레포 없이 저장소 하나로 관리하는 플러그인이면 이 절차의 대상이 아니다. 게시하지 않고 그렇게 보고한다.

## 1. 대상을 확정하고 한 번 확인받는다

```bash
gh repo view <host>/<owner>/<repo> --json url,visibility,mergeCommitAllowed
```

- 미러가 없으면 **게시를 중단**하고 저장소를 만들지 묻는다. 비슷한 이름의 저장소나 모노레포로 바꾸지 않는다.
- 주제 이름은 `<repo>-<YYYYMMDD>`, 브랜치는 `pr-assets/<주제>`, 폴더는 `docs/pr-assets/<주제>`이다. 날짜를 넣어야 다음에 다시 게시할 때 main의 옛 그림과 충돌하지 않는다.
- 중단하고 버린 이전 시도의 브랜치가 미러에 남아 있으면(`git ls-remote --heads <미러 주소> pr-assets/<주제>`) 새 그림이 그 위에 쌓여, 버린 그림까지 `main` 이력에 들어간다. 이때는 주제 이름 뒤에 `-2`를 붙인다. 같은 게시를 이어서 할 때는 그대로 쓴다.
- 모노레포의 릴리스 스크립트가 미러에만 있는 커밋을 merge로 보존하는지 읽어 확인한다. fast-forward로만 push하면 이 병합 뒤 그 미러의 릴리스가 계속 non-fast-forward로 실패하므로, **게시를 중단**하고 릴리스 스크립트를 먼저 고쳐야 한다고 보고한다. 그림을 `plugins/<repo>/`로 복사하는 것은 해법이 아니다. 그 커밋이 조상에 없어 계속 거절되고, 그림이 플러그인에 섞여 배포된다.
- 스킬이 하나라도 실패해 PNG가 2N장이 아니면 게시하지 않는다. 5단계 보고를 `[WARN]`으로 내고, 실패한 스킬을 고친 뒤 게시한다.

push 전에 아래를 **한 번** 보여 주고 확인받는다. 사용자가 이번 요청에서 "올려 줘"라고 분명히 했으면 보여 주기만 하고 진행한다. 물을 수 없는 무인 실행인데 그런 요청이 없으면 게시하지 않는다.

```
그림:   <host>/<owner>/<repo> (<PUBLIC|PRIVATE>)  pr-assets/<주제> → PR → main 에 merge commit, PNG <2N>장
이슈:   <host>/<owner>/<모노레포>  새 이슈 1개 + 코멘트 <N>개
릴리스: 미러 쪽 커밋 보존 확인됨 (<확인한 스크립트 경로>)
```

공개 미러의 main에 들어간 그림은 누구나 보고, 이력에서 지울 수 없다. 비공개 화면·데이터·내부 URL이 있으면 올리지 않는다.

## 2. 그림을 올린다

미러를 임시 폴더에 전체 클론하고(`--depth` 금지), 스킬별 PNG 2N장을 한 번에 올린다.

```bash
git clone -q <미러 주소> <out>/mirror && cd <out>/mirror
bash "$_eli5/scripts/publish_assets.sh" pr-assets/<주제> docs/pr-assets/<주제> <out>/*/*-explain.png <out>/*/*-compare.png > <out>/urls.txt
wc -l < <out>/urls.txt   # 2N+1: 커밋 1행 + 주소 2N행
```

출력은 **리다이렉트로 파일에 전부** 받는다. `| tee … | head`로 받지 않는다. 행 수가 2N+1이 아니면 다음 단계로 가지 않는다.

## 3~5. 공통 이력을 만들고, 병합하고, 검증한다

같은 클론에서 명령 하나로 한다.

```bash
bash "$_eli5/scripts/merge_assets.sh" pr-assets/<주제> <2N> <out>/urls.txt
```

| 단계 | 스크립트가 하는 일 |
|---|---|
| 3 | 부모 없는 그림 브랜치에 `main`을 합친 커밋을 올린다(`git merge --allow-unrelated-histories`와 같은 결과) |
| 4 | base `main`으로 PR을 만들고 `gh pr merge --merge --delete-branch`로 병합한다 |
| 5 | 고정 주소의 커밋이 `main`의 조상인지, 그림이 모두 `main`과 GitHub API에 있는지 본다 |

- `[OK] merged pr=… main=… commit=… files=<2N>`이 나와야 6으로 간다. `[FAIL]`이면 이슈를 만들지 말고 이유를 보고한다. 원인을 고친 뒤 같은 명령을 다시 실행하면 이어서 한다.
- **merge commit만 쓴다.** 이슈의 그림 주소는 커밋에 고정되어 있다. rebase나 squash로 병합하면 그 커밋이 `main` 밖에 남아, 브랜치를 지운 뒤 사라질 수 있다.
- `step=` 번호는 이 문서의 단계다. 스킬 보고에는 `step=6 reason=publish-flow <번호>: <이유>`로 옮긴다.
- 리뷰 승인이나 CI 때문에 병합이 막히면 우회하지 않는다. PR 주소를 보고하고 멈춘다.

손으로 다시 확인할 때(미러 클론에서):

```bash
git fetch -q origin main
git merge-base --is-ancestor <커밋> origin/main && echo ancestor
git ls-tree -r --name-only origin/main -- docs/pr-assets/<주제> | grep -c '\.png$'   # 2N
gh api --hostname <host> "repos/<owner>/<repo>/contents/docs/pr-assets/<주제>/<파일>?ref=<커밋>" --jq .sha
```

## 6. 정리 이슈와 코멘트를 단다

**이슈 하나**를 모노레포에 새로 만든다(`gh issue create -R <host>/<owner>/<모노레포> --title … --body-file …`). 같은 게시를 이어서 하는 중이면 앞서 만든 이슈를 쓴다.

```markdown
<플러그인> 스킬 <N>개를 스킬마다 그림 2장(설명 장 · 전·후 예제 장)으로 설명합니다. 그림은 아래 코멘트에 있습니다.

| 스킬 | 설명 장 | 전·후 예제 장 |
|---|---|---|
| `<skill>` | `docs/pr-assets/<주제>/<skill>-explain.png` | `docs/pr-assets/<주제>/<skill>-compare.png` |

**그림 보관** — 저장소 <미러 주소> · 커밋 `<커밋>` · PR <PR 주소>
```

**스킬마다 코멘트 하나**를 단다. `<img>` 주소는 `urls.txt`에서 그대로 옮긴다.

```markdown
## <skill> — <무엇을 정해 주는 스킬인지 한 문장>

<img src="<explain 주소>" alt="<skill> 설명 장" width="960">

<img src="<compare 주소>" alt="<skill> 전·후 예제 장 (가상 예제)" width="960">

<details><summary><b>자세히 보기 — 원문 출처 · 장 구성 · 검증</b></summary>

- 원문: `<원문 저장소>@<sha>` `<SKILL.md 경로>`
- 장 구성: 설명 장(문제 · 정해 주는 것 · 순서 · 원문의 값), 전·후 예제 장(표지 <A~E>)
- 가상 예제 — 실제 스킬 실행 결과가 아님
- 검증: <텍스트 검증 결과, PNG를 직접 열어 봤는지>

</details>
```

게시는 `comment.py`로 한다. `--key`를 스킬 이름으로 주면 다시 실행해도 코멘트가 늘지 않고, 그림이 저장소에 없으면 게시 전에 멈춘다. 먼저 `--post` 없이 미리 보고, 이어서 `--post`를 붙인다.

```bash
GH_HOST=<host> python3 "$_eli5/scripts/comment.py" --repo <owner>/<모노레포> --number <이슈> --key <skill> --body-file <out>/<skill>/comment.md --post
```

일부 코멘트만 실패하면 나머지는 계속하고, 실패한 스킬을 보고에 적는다.

## 함정 (실측)

- **URL 목록이 잘린다** — `publish_assets.sh … | tee f | head`는 `head`가 먼저 끝나 `tee`가 SIGPIPE로 죽는다. push는 이미 끝났으므로, 리다이렉트로 같은 명령을 다시 실행하면 같은 커밋의 목록이 나온다.
- **`no history in common with main`** — 그림 브랜치는 부모 없는 커밋이라 GitHub이 PR 생성을 거부한다. 3단계가 푼다.
- **비공개 미러의 그림 주소가 익명 `curl`에 404** — 정상이다. 권한이 있는 사람의 브라우저에서는 보인다. 확인은 `gh api …/contents/<경로>?ref=<커밋>`으로 한다.
- **main에 같은 경로의 다른 그림이 있다** — 3단계가 덮어쓰지 않고 멈춘다. 새 주제 이름으로 2단계부터 다시 한다.
