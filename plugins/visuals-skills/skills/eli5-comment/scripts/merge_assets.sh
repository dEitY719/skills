#!/usr/bin/env bash
# publish_assets.sh 가 pr-assets/<주제> 브랜치에 올린 그림을 PR 로 원격 main 에 merge commit 병합하고, 고정 주소가 살아 있는지 확인한다.
#
#   bash <스킬 폴더>/scripts/merge_assets.sh <브랜치> <그림 수> <publish_assets.sh 출력을 저장한 파일>
#   예) bash <스킬 폴더>/scripts/merge_assets.sh pr-assets/order-export 4 out/urls.txt
#
# - 그림을 올린 저장소의 전체 클론(shallow 아님)에서 실행한다. 작업 트리·현재 브랜치·인덱스는 건드리지 않는다.
# - 순서: 1 저장소 확인 → 2 URL 목록 확인(그림 수+1 행) → 3 무공통이력 우회 → 4 PR 생성·병합 → 5 조상·blob 검증.
# - 3: pr-assets/* 는 부모 없는 커밋이라 GitHub 이 PR 생성을 거부한다. main 을 합친 커밋을 브랜치에 올려 공통 이력을 만든다.
# - 4: merge commit 만 쓴다. rebase·squash 는 고정 주소의 커밋을 main 밖에 남겨, 브랜치를 지우면 그림이 사라질 수 있다.
# - 도중에 멈췄으면 같은 명령을 다시 실행한다. 끝난 단계는 건너뛴다.
set -euo pipefail

fail() {
  printf '[FAIL] merge_assets step=%s reason=%s\n' "$1" "$2" >&2
  exit 1
}

if [[ $# -ne 3 || "$1" != pr-assets/?* || ! "$2" =~ ^[1-9][0-9]*$ || ! -f "$3" ]]; then
  sed -n '2,11p' "$0" >&2
  exit 2
fi
BRANCH="$1"
COUNT="$2"
LIST="$3"
REMOTE="${ELI5_REMOTE:-origin}"

# 1. push 한 원격과 같은 저장소를 gh 에 넘긴다(gh 의 기본 저장소가 아니라).
[[ "$(git rev-parse --is-shallow-repository)" == false ]] || fail 1 "shallow 클론에서는 조상을 확인할 수 없음 — 전체 클론에서 실행"
info="$(gh repo view "$(git remote get-url "$REMOTE")" --json url,mergeCommitAllowed --jq '[.url, .mergeCommitAllowed] | @tsv')" ||
  fail 1 "저장소를 확인할 수 없음"
IFS=$'\t' read -r URL ALLOWED <<<"$info"
[[ "$ALLOWED" == true ]] || fail 1 "$URL 이 merge commit 병합을 허용하지 않음 — 저장소 설정을 켜야 함"
SLUG="${URL#https://}" # HOST/OWNER/REPO
HOST="${SLUG%%/*}"

# 2. 잘렸거나, 이름이 겹쳤거나, 다른 저장소의 목록이면 여기서 막는다.
COMMIT="$(sed -nE '1s/^commit ([0-9a-f]{40,64})$/\1/p' "$LIST")"
[[ -n "$COMMIT" ]] || fail 2 "$LIST 첫 행이 'commit <SHA>' 가 아님"
[[ "$(grep -c '' "$LIST")" -eq $((COUNT + 1)) ]] || fail 2 "$LIST 가 $((COUNT + 1)) 행이 아님 — 출력이 잘렸는지 확인"
PATHS=()
while IFS= read -r line || [[ -n "$line" ]]; do # 개행 없이 잘린 마지막 행도 검사한다
  p="${line#"$URL/blob/$COMMIT/"}"
  [[ "$p" != "$line" && "$p" == *'?raw=true' ]] || fail 2 "$URL 의 $COMMIT 고정 주소가 아님: $line"
  PATHS+=("${p%'?raw=true'}")
done < <(tail -n +2 "$LIST")
[[ -z "$(printf '%s\n' "${PATHS[@]}" | sort | uniq -d)" ]] || fail 2 "같은 주소가 겹침 — 파일 이름은 서로 달라야 함"

fetch_main() {
  git fetch -q "$REMOTE" refs/heads/main || fail "$1" "$REMOTE main 을 가져올 수 없음"
  MAIN="$(git rev-parse FETCH_HEAD)"
}

fetch_main 3
if git merge-base --is-ancestor "$COMMIT" "$MAIN" 2>/dev/null; then
  PR="$(gh pr list -R "$SLUG" --head "$BRANCH" --base main --state merged --json url --jq '.[0].url // empty')" || fail 4 "PR 을 조회할 수 없음"
else
  # 3. 무공통이력 우회. 워크트리 없이 병합 커밋을 만든다.
  git fetch -q "$REMOTE" "refs/heads/$BRANCH" || fail 3 "원격에 $BRANCH 가 없음"
  TIP="$(git rev-parse FETCH_HEAD)"
  git merge-base --is-ancestor "$COMMIT" "$TIP" || fail 3 "$COMMIT 이 $BRANCH 에 없음"
  if ! git merge-base "$MAIN" "$TIP" >/dev/null; then
    rc=0
    TREE="$(git merge-tree --write-tree --allow-unrelated-histories "$MAIN" "$TIP")" || rc=$?
    [[ "$rc" -ne 1 ]] || fail 3 "main 에 같은 경로의 다른 파일이 있음 — 새 주제 이름으로 다시 올릴 것"
    [[ "$rc" -eq 0 ]] || fail 3 "git merge-tree 실패(exit $rc) — git 2.38 이상이 필요함"
    TIP="$(git commit-tree "$TREE" -p "$TIP" -p "$MAIN" -m "chore: main 을 $BRANCH 에 병합 (공통 이력 만들기)")"
    PUSH=1
  fi
  # 되돌릴 수 없는 main 병합이므로, 그림 폴더 밖을 건드리는 브랜치는 올리지 않는다.
  git diff --quiet "$MAIN...$TIP" -- ':(top)' ":(top,exclude,literal)$(dirname "${PATHS[0]}")" ||
    fail 3 "$BRANCH 에 $(dirname "${PATHS[0]}") 밖의 변경이 섞여 있음 — 새 주제 이름으로 다시 올릴 것"
  if [[ -n "${PUSH:-}" ]]; then
    git push -q --no-verify "$REMOTE" "$TIP:refs/heads/$BRANCH" || fail 3 "$BRANCH push 실패"
  fi

  # 4. PR 생성·병합
  PR="$(gh pr list -R "$SLUG" --head "$BRANCH" --base main --state open --json url --jq '.[0].url // empty')" || fail 4 "PR 을 조회할 수 없음"
  if [[ -z "$PR" ]]; then
    PR="$(gh pr create -R "$SLUG" --base main --head "$BRANCH" --title "docs: 그림 $COUNT 장 — ${BRANCH#pr-assets/}" \
      --body "이슈에 넣은 그림 주소가 커밋 $COMMIT 에 고정되어 있습니다. merge commit 으로만 병합하세요(rebase·squash 금지).")" || fail 4 "PR 생성 실패"
  fi
  gh pr merge "$PR" -R "$SLUG" --merge --match-head-commit "$TIP" --delete-branch >&2 ||
    fail 4 "$PR 병합 실패 — 원인을 고치고 같은 명령을 다시 실행"
  fetch_main 5
fi

# 5. 검증: 조상, main 에 파일, API 의 blob (비공개 저장소는 익명 curl 이 404 라 API 로 본다)
git merge-base --is-ancestor "$COMMIT" "$MAIN" ||
  fail 5 "$COMMIT 이 main 의 조상이 아님(rebase·squash 병합 또는 병합 대기). 그림을 지키려면: git push $REMOTE $COMMIT:refs/heads/$BRANCH"
for p in "${PATHS[@]}"; do
  want="$(git rev-parse -q --verify "$COMMIT:$p")" || fail 5 "$COMMIT 에 $p 가 없음"
  git cat-file -e "$MAIN:$p" 2>/dev/null || fail 5 "main 에 $p 가 없음"
  got="$(gh api --hostname "$HOST" "repos/${SLUG#*/}/contents/$p?ref=$COMMIT" --jq .sha)" || fail 5 "API 에서 $p 를 읽을 수 없음"
  [[ "$got" == "$want" ]] || fail 5 "API 의 $p 가 올린 파일과 다름"
done
printf '[OK] merged pr=%s main=%s commit=%s files=%s\n' "${PR:-unknown}" "$MAIN" "$COMMIT" "$COUNT"
