#!/usr/bin/env bash
# 그림(PNG·HTML)을 코드와 섞이지 않는 그림 전용 브랜치에 커밋해 올리고, 코멘트에 넣을 주소를 출력한다.
#
#   bash <스킬 폴더>/scripts/publish_assets.sh [--dry-run] <브랜치> <폴더> <파일>...
#   예) bash <스킬 폴더>/scripts/publish_assets.sh pr-assets/order-export order-export out/*.png
#   bash <스킬 폴더>/scripts/publish_assets.sh [--dry-run] --in-repo <폴더> <파일>...
#   예) bash <스킬 폴더>/scripts/publish_assets.sh --in-repo docs/pr-assets out/pr42-card.png
#
# - 브랜치 이름은 pr-assets/<주제> 만 받는다. 코드 브랜치에 그림 커밋을 올리는 사고를 막는다.
# - 작업 트리·현재 브랜치·인덱스를 건드리지 않는다(임시 인덱스로 커밋을 만든다).
# - 원격에 브랜치가 있으면 그 위에 쌓고, 없으면 부모 없는 커밋으로 새로 만든다.
# - 커밋 SHA 고정 주소(blob/<sha>/...?raw=true)를 쓰므로 나중에 브랜치가 바뀌어도 코멘트 그림은 그대로다.
# - 그림 전용 브랜치에는 코드가 없어, 작업 트리 전체를 검사하는 pre-push 훅을 건너뛴다(--no-verify).
# - --dry-run 이면 커밋만 만들고 push 하지 않는다.
# - --in-repo: 그림 브랜치 대신 지금 작업 브랜치에 <폴더>/<이름> 으로 커밋하고 그 브랜치를 push 한 뒤,
#   그 head 커밋 고정 주소를 출력한다. 그림이 PR 과 함께 base 에 머지되므로 브랜치를 지워도 남는다.
#   그 경로들만 커밋한다(이미 스테이징된 다른 변경은 그대로 둔다). 내용이 같으면 새 커밋 없이 HEAD 를 쓴다.
#   분리된 HEAD 와 main·master 브랜치는 거부한다. 코드 브랜치이므로 훅은 건너뛰지 않는다. --dry-run 도 로컬 커밋은 만든다.
set -euo pipefail

DRY=0
IN_REPO=0
while [[ "${1:-}" == --dry-run || "${1:-}" == --in-repo ]]; do
  [[ "$1" == --dry-run ]] && DRY=1 || IN_REPO=1
  shift
done
REMOTE="${ELI5_REMOTE:-origin}"

# 커밋 고정 주소 출력. 웹 주소: gh 가 있으면 저장소 주소를, 없으면 remote URL 을 https 로 바꿔 쓴다.
print_urls() {
  local url f
  local remote_url
  remote_url="$(git remote get-url "$REMOTE")"
  # gh 에 이 remote 주소를 넘겨 그 저장소의 주소를 받는다(gh 의 기본 저장소가 아니라 push 한 곳).
  if ! url="$(gh repo view "$remote_url" --json url --jq .url 2>/dev/null)" || [[ -z "$url" ]]; then
    url="$(printf '%s\n' "$remote_url" | sed -E 's#^git@([^:]+):#https://\1/#; s#\.git$##')"
  fi
  echo "commit $COMMIT"
  [[ "$DRY" == 1 ]] && echo "(dry-run: push 하지 않음)"
  for f in "$@"; do
    echo "$url/blob/$COMMIT/$DIR/$(basename "$f")?raw=true"
  done
}

if [[ "$IN_REPO" == 1 ]]; then
  if [[ $# -lt 2 ]]; then
    sed -n '2,18p' "$0" >&2
    exit 2
  fi
  DIR="${1%/}"
  shift
  case "/$DIR/" in
    //* | *//* | */../* | */./*)
      echo "폴더는 저장소 루트 기준 상대 경로여야 합니다. 받은 값: $DIR" >&2
      exit 2
      ;;
  esac
  BRANCH="$(git symbolic-ref --short -q HEAD)" || {
    echo "분리된 HEAD 에는 올리지 않습니다 — PR 브랜치를 체크아웃하세요." >&2
    exit 2
  }
  case "$BRANCH" in
    main | master)
      echo "기본 브랜치($BRANCH)에는 올리지 않습니다 — PR 브랜치에서 실행하세요." >&2
      exit 2
      ;;
  esac
  TOP="$(git rev-parse --show-toplevel)"
  mkdir -p "$TOP/$DIR"
  PATHS=()
  for f in "$@"; do
    [[ -f "$f" ]] || { echo "파일이 없습니다: $f" >&2; exit 1; }
    p="$DIR/$(basename "$f")"
    [[ "$f" -ef "$TOP/$p" ]] || cp "$f" "$TOP/$p"
    PATHS+=("$p")
  done
  git -C "$TOP" add -- "${PATHS[@]}"
  if git -C "$TOP" diff --cached --quiet HEAD -- "${PATHS[@]}"; then
    echo "(바뀐 파일이 없어 기존 커밋을 그대로 씁니다)" >&2
  else
    git -C "$TOP" commit -q -m "docs: eli5-comment 그림 — $DIR ($# 개)" -- "${PATHS[@]}"
  fi
  COMMIT="$(git rev-parse HEAD)"
  # 내용이 같아도 push 한다: 앞선 실행이 커밋만 하고 push 전에 멈췄을 수 있다(재개).
  [[ "$DRY" == 1 ]] || git -C "$TOP" push -q "$REMOTE" "HEAD:refs/heads/$BRANCH"
  print_urls "$@"
  exit 0
fi

if [[ $# -lt 3 ]]; then
  sed -n '2,18p' "$0" >&2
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

print_urls "$@"