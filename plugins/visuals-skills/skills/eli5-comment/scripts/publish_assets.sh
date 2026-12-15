#!/usr/bin/env bash
# 그림(PNG·HTML)을 코드와 섞이지 않는 그림 전용 브랜치에 커밋해 올리고, 코멘트에 넣을 주소를 출력한다.
#
#   bash <스킬 폴더>/scripts/publish_assets.sh [--dry-run] <브랜치> <폴더> <파일>...
#   예) bash <스킬 폴더>/scripts/publish_assets.sh pr-assets/order-export order-export out/*.png
#
# - 브랜치 이름은 pr-assets/<주제> 만 받는다. 코드 브랜치에 그림 커밋을 올리는 사고를 막는다.
# - 작업 트리·현재 브랜치·인덱스를 건드리지 않는다(임시 인덱스로 커밋을 만든다).
# - 원격에 브랜치가 있으면 그 위에 쌓고, 없으면 부모 없는 커밋으로 새로 만든다.
# - 커밋 SHA 고정 주소(blob/<sha>/...?raw=true)를 쓰므로 나중에 브랜치가 바뀌어도 코멘트 그림은 그대로다.
# - 그림 전용 브랜치에는 코드가 없어, 작업 트리 전체를 검사하는 pre-push 훅을 건너뛴다(--no-verify).
# - --dry-run 이면 커밋만 만들고 push 하지 않는다.
set -euo pipefail

DRY=0
if [[ "${1:-}" == "--dry-run" ]]; then
  DRY=1
  shift
fi
if [[ $# -lt 3 ]]; then
  sed -n '2,12p' "$0" >&2
  exit 2
fi
BRANCH="$1"
DIR="${2%/}"
shift 2

case "$BRANCH" in
  pr-assets/?*) ;;
  *)
    echo "그림 전용 브랜치 이름은 pr-assets/<주제> 여야 합니다. 받은 값: $BRANCH" >&2
    exit 2
    ;;
esac
git check-ref-format "refs/heads/$BRANCH" || {
  echo "브랜치 이름으로 쓸 수 없는 값입니다: $BRANCH" >&2
  exit 2
}

REMOTE="${ELI5_REMOTE:-origin}"
TMP_INDEX="$(mktemp "${TMPDIR:-/tmp}/eli5-comment-index.XXXXXX")"
rm -f "$TMP_INDEX" # git 은 0바이트 인덱스 파일을 깨진 것으로 본다
trap 'rm -f "$TMP_INDEX"' EXIT
export GIT_INDEX_FILE="$TMP_INDEX"

PARENT=""
if git ls-remote --exit-code --heads "$REMOTE" "$BRANCH" >/dev/null 2>&1; then
  git fetch -q "$REMOTE" "refs/heads/$BRANCH"
  PARENT="$(git rev-parse FETCH_HEAD)"
  git read-tree "$PARENT"
else
  git read-tree --empty
fi

for f in "$@"; do
  [[ -f "$f" ]] || { echo "파일이 없습니다: $f" >&2; exit 1; }
  h="$(git hash-object -w "$f")"
  git update-index --add --cacheinfo "100644,$h,$DIR/$(basename "$f")"
done

TREE="$(git write-tree)"
MSG="chore: eli5-comment 그림 — $DIR ($# 개)"
if [[ -n "$PARENT" ]]; then
  if [[ "$TREE" == "$(git rev-parse "$PARENT^{tree}")" ]]; then
    COMMIT="$PARENT"
    echo "(바뀐 파일이 없어 기존 커밋을 그대로 씁니다)" >&2
  else
    COMMIT="$(printf '%s\n' "$MSG" | git commit-tree "$TREE" -p "$PARENT")"
  fi
else
  COMMIT="$(printf '%s\n' "$MSG" | git commit-tree "$TREE")"
fi

if [[ "$DRY" == 0 && "$COMMIT" != "$PARENT" ]]; then
  git push -q --no-verify "$REMOTE" "$COMMIT:refs/heads/$BRANCH"
fi

# 웹 주소: gh 가 있으면 저장소 주소를, 없으면 remote URL 을 https 로 바꿔 쓴다.
if URL="$(gh repo view --json url --jq .url 2>/dev/null)" && [[ -n "$URL" ]]; then
  :
else
  URL="$(git remote get-url "$REMOTE" | sed -E 's#^git@([^:]+):#https://\1/#; s#\.git$##')"
fi

echo "commit $COMMIT"
[[ "$DRY" == 1 ]] && echo "(dry-run: push 하지 않음)"
for f in "$@"; do
  echo "$URL/blob/$COMMIT/$DIR/$(basename "$f")?raw=true"
done