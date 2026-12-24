#!/usr/bin/env bash
# eli5-comment 스크립트 시험. 실제 GitHub 에 접속하지 않는다.
#
#   bash <스킬 폴더>/tests/run-tests.sh
#
# - build_sheets.py: 네 종류 장을 모두 쓰는 명세로 HTML 을 만들고, 잘못된 명세는 거부하는지 본다.
# - publish_assets.sh: 임시 bare 저장소를 원격으로 삼아 push·고정 주소·두 번째 커밋을 보고,
#   pr-assets/* 가 아닌 브랜치 이름은 거부하는지 본다.
# - publish_assets.sh --in-repo: 작업 브랜치에 docs/pr-assets/<이름> 커밋·push·head 고정 주소, 재실행, 거부 경우를 본다.
# - merge_assets.sh: 가짜 gh 와 bare 저장소로 무공통이력 우회 → PR → merge commit → 조상·blob 검증과 거부 경우를 본다.
# - comment.py: 가짜 gh 로 미리 보기 / 새 코멘트 / 같은 key 고침 / 없는 그림 거부 / --repin 을 본다.
# - render_png.mjs: playwright 와 Chromium 이 있으면 PNG 크기까지 본다(없으면 exit 3 → 건너뜀).
# 픽스처는 모두 이 파일이 임시 디렉터리에 만든다.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPTS="$(cd "$HERE/../scripts" && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
# publish_assets.sh 가 commit-tree 를 쓰므로, git 사용자 설정이 없는 CI 에서도 돌게 한다.
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid

pass=0
fail=0
ok() { pass=$((pass + 1)); printf 'ok   - %s\n' "$1"; }
not_ok() { fail=$((fail + 1)); printf 'FAIL - %s\n' "$1"; }
check() { if eval "$2"; then ok "$1"; else not_ok "$1"; fi; }

# ── 픽스처: 1280x900 PNG 한 장(표준 라이브러리로 만든다) ──────────────
mkdir -p "$WORK/spec/shots"
python3 - "$WORK/spec/shots/screen.png" <<'PY'
import struct, sys, zlib
w, h = 1280, 900
raw = b"".join(b"\x00" + bytes([240, 244, 250]) * w for _ in range(h))
def chunk(t, d): return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b"")
open(sys.argv[1], "wb").write(png)
PY

cat > "$WORK/spec/spec.json" <<'JSON'
{
  "title": "시험",
  "refs": {"order": ["101", "102"]},
  "sheets": [
    {"id": "card", "kind": "change", "tag": "이슈 #101", "title": "결론 <script>alert(1)</script> **굵게** `코드`",
     "before": {"items": [{"t": "전 1", "d": "이유"}]}, "after": {"items": [{"t": "후 1"}]},
     "image": "shots/screen.png", "crop_left": 100, "crop_right": 700, "markers": [{"key": "A", "y": 200, "x": 650, "title": "표지", "refs": ["102"]}],
     "compare": {"before": {"image": "shots/screen.png", "crop_left": 0, "crop_right": 620}, "after": {"image": "shots/screen.png", "markers": [{"key": "B", "y": 10, "x": 10}]}, "notes": [{"key": "B", "title": "바뀐 곳"}]},
     "flow": {"lanes": [{"label": "전", "tone": "before", "steps": [{"t": "요청"}, {"t": "옛 단계", "state": "removed", "key": "1"}]},
                        {"label": "후", "tone": "after", "steps": [{"t": "요청"}, {"t": "새 단계", "state": "new", "via": "넘김"}, {"t": "고친 단계", "state": "changed"}]}],
              "notes": [{"key": "1", "title": "없앤 이유"}]},
     "terms": [{"t": "API", "d": "화면이 서버에 숫자를 물어보는 창구"}],
     "thumbs": [{"image": "shots/screen.png", "w": 400, "title": "작은 화면"}],
     "decide": {"items": [{"t": "정할 것", "d": "이유"}]},
     "tiles": [{"big": "3", "title": "테스트"}], "unverified": {"items": ["운영 미확인"]}},
    {"id": "map", "kind": "screen-map", "title": "지도", "image": "shots/screen.png", "crop_top": 60,
     "markers": [{"key": "A", "y": 100, "title": "가", "refs": [101, 999, "설명"]}],
     "hidden": {"text": "안 보임", "refs": [102]},
     "thumbs": [{"image": "shots/screen.png", "x": 0, "y": 0, "w": 600, "title": "썸네일"}]},
    {"id": "layers", "kind": "layers", "title": "층",
     "bands": [{"title": "바닥", "tone": "base", "rows": [{"n": 1, "ids": ["이슈 #101"], "title": "규칙", "where": "A"}]}],
     "side": [{"title": "규칙", "rules": [{"t": "하나", "d": "왜"}]}, {"title": "설명", "callout": ["줄"]}]},
    {"id": "next", "kind": "checks-next", "title": "다음",
     "tiles": [{"big": "1", "title": "t"}], "steps": [{"title": "정할 것", "items": [{"t": "a", "d": "b"}]}],
     "unverified": {"title": "못 한 것", "items": ["x"]}}
  ]
}
JSON

# ── build_sheets.py ─────────────────────────────────────────────────
OUT="$WORK/out/sheets.html"
python3 "$SCRIPTS/build_sheets.py" "$WORK/spec/spec.json" "$OUT" >/dev/null
check "build: 장 4개" '[[ $(grep -o "class='"'"'sheet'"'"'" "$OUT" | wc -l) -eq 4 ]]'
check "build: 장 id 유지" 'grep -q "id='"'"'card'"'"'" "$OUT" && grep -q "id='"'"'next'"'"'" "$OUT"'
check "build: 명세 속 HTML 은 이스케이프" '! grep -q "<script>alert" "$OUT" && grep -q "&lt;script&gt;" "$OUT"'
check "build: **굵게**·\`코드\` 변환" 'grep -q "<b>굵게</b>" "$OUT" && grep -q "<code>코드</code>" "$OUT"'
check "build: 순서 꼬리표(①#101)" 'grep -q "<b>1</b>#101" "$OUT"'
check "build: 순서 밖 번호는 #번호만" 'grep -q "ref plain.>#999" "$OUT"'
check "build: 스크린샷을 HTML 에 넣음" 'grep -q "data:image/png;base64," "$OUT"'
check "build: 화면 전·후 두 칸" 'grep -q "pill before" "$OUT" && grep -q "pill after" "$OUT"'
check "build: 흐름 단계 상태(새로·바뀜·없앰)" 'grep -q "st new" "$OUT" && grep -q "st changed" "$OUT" && grep -q "st removed" "$OUT"'
check "build: 상태가 있으면 흐름 색 풀이가 나옴" 'grep -q "새로 생긴 단계" "$OUT"'
check "build: 흐름 화살표 글" 'grep -q "<small>넘김</small>" "$OUT"'
check "build: 정할 것 칸" 'grep -q "class='"'"'decide'"'"'" "$OUT"'
check "build: PR 장의 작은 화면" 'grep -q "작은 화면" "$OUT"'
check "build: 용어 칸" 'grep -q "class='"'"'terms'"'"'" "$OUT" && grep -q "창구" "$OUT"'

bad() { # 이름, 명세 JSON → build 가 실패해야 한다
  printf '%s' "$2" > "$WORK/spec/bad.json"
  if python3 "$SCRIPTS/build_sheets.py" "$WORK/spec/bad.json" "$WORK/out/bad.html" >/dev/null 2>"$WORK/err"; then
    not_ok "거부: $1"
  else
    ok "거부: $1 — $(sed -n 1p "$WORK/err")"
  fi
}
bad "모르는 kind" '{"sheets":[{"kind":"pie","title":"x"}]}'
bad "제목 없음" '{"sheets":[{"kind":"layers"}]}'
bad "없는 그림" '{"sheets":[{"kind":"screen-map","title":"x","image":"shots/none.png"}]}'
bad "겹치는 id" '{"sheets":[{"id":"a","kind":"layers","title":"x"},{"id":"a","kind":"layers","title":"y"}]}'
bad "빈 sheets" '{"sheets":[]}'
bad "모르는 흐름 상태" '{"sheets":[{"kind":"change","title":"x","flow":{"lanes":[{"steps":[{"t":"a","state":"moved"}]}]}}]}'

# ── publish_assets.sh ───────────────────────────────────────────────
git init -q --bare "$WORK/remote.git"
git init -q "$WORK/repo"
(
  cd "$WORK/repo"
  git -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m init
  git remote add origin "$WORK/remote.git"
  echo a > "$WORK/a.png"
  echo b > "$WORK/b.png"
  PATH="/usr/bin:/bin" bash "$SCRIPTS/publish_assets.sh" pr-assets/t topic "$WORK/a.png" "$WORK/b.png" > "$WORK/pub1" 2>&1
  echo c > "$WORK/a.png"
  PATH="/usr/bin:/bin" bash "$SCRIPTS/publish_assets.sh" pr-assets/t topic "$WORK/a.png" > "$WORK/pub2" 2>&1
  PATH="/usr/bin:/bin" bash "$SCRIPTS/publish_assets.sh" --dry-run pr-assets/t topic "$WORK/a.png" > "$WORK/pub3" 2>&1
  git status --porcelain > "$WORK/status"
  git rev-parse --abbrev-ref HEAD > "$WORK/head"
) || true
# shellcheck disable=SC2034 # C1·C2 는 check() 의 eval 문자열 안에서 쓴다
C1="$(awk '/^commit/{print $2}' "$WORK/pub1")"
# shellcheck disable=SC2034
C2="$(awk '/^commit/{print $2}' "$WORK/pub2")"
check "publish: 원격 브랜치 생성" '[[ "$(git --git-dir="$WORK/remote.git" rev-parse pr-assets/t 2>/dev/null)" == "$C2" ]]'
check "publish: 두 번째는 첫 커밋 위에 쌓임" '[[ "$(git --git-dir="$WORK/remote.git" rev-parse "$C2^" 2>/dev/null)" == "$C1" ]]'
check "publish: 앞서 올린 파일 유지" '[[ "$(git --git-dir="$WORK/remote.git" show "$C2:topic/b.png")" == b ]]'
check "publish: 새 내용 반영" '[[ "$(git --git-dir="$WORK/remote.git" show "$C2:topic/a.png")" == c ]]'
check "publish: 커밋 고정 주소 출력" 'grep -q "/blob/$C1/topic/a.png?raw=true" "$WORK/pub1"'
check "publish: 바뀐 것 없으면 같은 커밋" 'grep -q "^commit $C2" "$WORK/pub3"'
check "publish: 작업 트리·브랜치 그대로" '[[ ! -s "$WORK/status" && "$(cat "$WORK/head")" == master || "$(cat "$WORK/head")" == main ]]'
for bad_branch in main master feature/x worktree-a pr-assets/ pr-assets/a..b xpr-assets/a; do
  rc=0
  (cd "$WORK/repo" && bash "$SCRIPTS/publish_assets.sh" --dry-run "$bad_branch" x "$WORK/a.png" >/dev/null 2>"$WORK/rej.err") || rc=$?
  check "publish: pr-assets/* 가 아닌 브랜치 거부 ($bad_branch)" '[[ "$rc" -eq 2 ]] && grep -qF "$bad_branch" "$WORK/rej.err"'
done

# ── publish_assets.sh --in-repo ─────────────────────────────────────
git init -q --bare "$WORK/remote2.git"
git init -q "$WORK/repo2"
(
  cd "$WORK/repo2"
  git commit -q --allow-empty -m init
  git remote add origin "$WORK/remote2.git"
  git checkout -q -b feat
  echo other > other.txt
  git add other.txt # 미리 스테이징된 다른 변경은 그림 커밋에 섞이면 안 된다
  echo p > "$WORK/pr7-card.png"
  PATH="/usr/bin:/bin" bash "$SCRIPTS/publish_assets.sh" --in-repo docs/pr-assets "$WORK/pr7-card.png" > "$WORK/in1" 2>&1
  PATH="/usr/bin:/bin" bash "$SCRIPTS/publish_assets.sh" --in-repo docs/pr-assets/ "$WORK/pr7-card.png" > "$WORK/in2" 2>&1
  git diff --cached --name-only > "$WORK/in-staged"
  git checkout -q --detach
  rc=0
  bash "$SCRIPTS/publish_assets.sh" --in-repo docs/pr-assets "$WORK/pr7-card.png" > /dev/null 2> "$WORK/in-detached" || rc=$?
  echo "$rc" > "$WORK/in-detached.rc"
  git checkout -q feat
  for bad_dir in /abs ../up docs/../x; do
    rc=0
    bash "$SCRIPTS/publish_assets.sh" --dry-run --in-repo "$bad_dir" "$WORK/pr7-card.png" > /dev/null 2>&1 || rc=$?
    echo "$bad_dir $rc" >> "$WORK/in-baddir"
  done
  git checkout -q -b main
  rc=0
  bash "$SCRIPTS/publish_assets.sh" --dry-run --in-repo docs/pr-assets "$WORK/pr7-card.png" > /dev/null 2>&1 || rc=$?
  echo "$rc" > "$WORK/in-main.rc"
) || true
# shellcheck disable=SC2034 # I1 은 check() 의 eval 문자열 안에서 쓴다
I1="$(awk '/^commit/{print $2}' "$WORK/in1")"
check "in-repo: 작업 브랜치에 커밋하고 push" '[[ -n "$I1" && "$(git --git-dir="$WORK/remote2.git" rev-parse feat 2>/dev/null)" == "$I1" ]]'
check "in-repo: docs/pr-assets/<이름> 경로에 커밋" '[[ "$(git --git-dir="$WORK/remote2.git" show "$I1:docs/pr-assets/pr7-card.png")" == p ]]'
check "in-repo: 그림 경로만 커밋(스테이징된 다른 파일은 남김)" '[[ "$(git --git-dir="$WORK/remote2.git" show --name-only --format= "$I1")" == docs/pr-assets/pr7-card.png ]] && grep -qx other.txt "$WORK/in-staged"'
check "in-repo: head 커밋 고정 주소 출력" 'grep -q "/blob/$I1/docs/pr-assets/pr7-card.png?raw=true" "$WORK/in1"'
check "in-repo: 같은 내용이면 새 커밋 없음(재개)" 'grep -q "^commit $I1" "$WORK/in2"'
check "in-repo: 분리된 HEAD 거부" '[[ "$(cat "$WORK/in-detached.rc")" == 2 ]] && grep -q "분리된 HEAD" "$WORK/in-detached"'
check "in-repo: 기본 브랜치 거부" '[[ "$(cat "$WORK/in-main.rc")" == 2 ]]'
check "in-repo: 절대·상위 경로 폴더 거부" '[[ "$(grep -c " 2$" "$WORK/in-baddir")" == 3 ]]'

# ── merge_assets.sh (가짜 gh + bare 저장소) ─────────────────────────
mkdir -p "$WORK/mbin"
cat > "$WORK/mbin/gh" <<'SH'
#!/usr/bin/env bash
# 가짜 gh: PR 을 $M_BARE 에 실제로 병합한다. GitHub 처럼 공통 이력이 없는 브랜치의 PR 은 거부한다.
echo "$*" >> "$M_LOG"
g() { git --git-dir="$M_BARE" "$@"; }
b=refs/heads/pr-assets/t
case "$*" in
  *mergeCommitAllowed*) printf 'https://git.example.invalid/o/m\t%s\n' "${M_ALLOW:-true}" ;;
  "repo view"*) echo "https://git.example.invalid/o/m" ;;
  "pr list"*) ;;
  "pr create"*)
    g merge-base main "$b" >/dev/null || { echo "pr-assets/t has no history in common with main" >&2; exit 1; }
    echo "https://git.example.invalid/o/m/pull/1" ;;
  "pr merge"*)
    [[ "$*" == *" --merge "* && "$*" == *"--match-head-commit $(g rev-parse "$b")"* ]] || { echo "bad merge args: $*" >&2; exit 1; }
    if [[ -n "${M_SQUASH:-}" ]]; then new=$(g commit-tree "$b^{tree}" -p main -m squash)
    else new=$(g commit-tree "$b^{tree}" -p main -p "$b" -m merge); fi
    g update-ref refs/heads/main "$new"
    [[ "$*" != *--delete-branch* ]] || g update-ref -d "$b" ;;
  "api --hostname git.example.invalid repos/o/m/contents/"*)
    [[ -z "${M_NOBLOB:-}" ]] || { echo "Not Found" >&2; exit 1; }
    p="${4#repos/o/m/contents/}"
    g rev-parse "${p#*\?ref=}:${p%%\?ref=*}" ;;
  *) echo "unexpected: $*" >&2; exit 9 ;;
esac
SH
chmod +x "$WORK/mbin/gh"
export M_LOG="$WORK/m.log" M_BARE="$WORK/mirror.git"
TOPIC=docs/pr-assets/t

new_mirror() { # main 에 플러그인 파일이 있는 미러와 그 클론을 새로 만들고, 그림 2장을 pr-assets/t 에 올린다
  rm -rf "$M_BARE" "$WORK/mirror"
  git init -q --bare -b main "$M_BARE"
  git clone -q "$M_BARE" "$WORK/mirror" 2>/dev/null
  mkdir -p "$WORK/mirror/$TOPIC"
  echo plugin > "$WORK/mirror/README.md"
  [[ -z "${1:-}" ]] || echo "$1" > "$WORK/mirror/$TOPIC/a.png"
  git -C "$WORK/mirror" add . && git -C "$WORK/mirror" commit -q -m init && git -C "$WORK/mirror" push -q origin HEAD:main
  (cd "$WORK/mirror" && PATH="$WORK/mbin:$PATH" bash "$SCRIPTS/publish_assets.sh" pr-assets/t "$TOPIC" "$WORK/a.png" "$WORK/b.png") > "$WORK/urls"
  # shellcheck disable=SC2034 # check() 의 eval 문자열 안에서 쓴다
  ORPHAN="$(awk '/^commit/{print $2}' "$WORK/urls")"
  : > "$M_LOG"
}
merge_a() { # 종료 코드는 $rc, 출력은 $WORK/m.out
  rc=0
  (cd "$WORK/mirror" && PATH="$WORK/mbin:$PATH" bash "$SCRIPTS/merge_assets.sh" "$@") > "$WORK/m.out" 2>&1 || rc=$?
}
mg() { git --git-dir="$M_BARE" "$@"; }

new_mirror
merge_a pr-assets/t 2 "$WORK/urls"
check "merge: 부모 없는 그림 브랜치를 PR 로 병합" '[[ "$rc" -eq 0 ]] && grep -q "^\[OK\] merged pr=https://git.example.invalid/o/m/pull/1 " "$WORK/m.out"'
check "merge: 고정 주소 커밋이 main 의 조상(merge commit)" 'mg merge-base --is-ancestor "$ORPHAN" main && [[ "$(mg rev-list --parents -1 main | wc -w)" -eq 3 ]]'
check "merge: 병합 뒤 그림 브랜치를 지움" '! mg rev-parse -q --verify refs/heads/pr-assets/t >/dev/null'
check "merge: 미러 파일과 그림이 main 에 함께 있음" '[[ "$(mg ls-tree -r --name-only main | tr "\n" " ")" == "README.md $TOPIC/a.png $TOPIC/b.png " ]]'
check "merge: 작업 트리는 그대로" '[[ -z "$(git -C "$WORK/mirror" status --porcelain)" ]]'
: > "$M_LOG"
merge_a pr-assets/t 2 "$WORK/urls"
check "merge: 이미 병합됐으면 검증만 다시 함(재개)" '[[ "$rc" -eq 0 ]] && ! grep -qE "^pr (create|merge)" "$M_LOG"'
M_NOBLOB=1 merge_a pr-assets/t 2 "$WORK/urls"
check "merge: API 에서 그림이 안 보이면 실패" '[[ "$rc" -eq 1 ]] && grep -q "step=5" "$WORK/m.out"'

new_mirror
sed -n '1,2p' "$WORK/urls" > "$WORK/urls.cut"
merge_a pr-assets/t 2 "$WORK/urls.cut"
check "merge: 잘린 URL 목록 거부(PR 안 만듦)" '[[ "$rc" -eq 1 ]] && grep -q "step=2" "$WORK/m.out" && ! grep -q "^pr " "$M_LOG"'
printf '%s' "$(sed '3s/raw=true$/ra/' "$WORK/urls")" > "$WORK/urls.tail"
merge_a pr-assets/t 2 "$WORK/urls.tail"
check "merge: 개행 없이 잘린 마지막 행 거부" '[[ "$rc" -eq 1 ]] && grep -q "step=2" "$WORK/m.out" && ! grep -q "^pr " "$M_LOG"'
sed '2p; 3d' "$WORK/urls" > "$WORK/urls.dup"
merge_a pr-assets/t 2 "$WORK/urls.dup"
check "merge: 같은 주소가 겹친 목록 거부" '[[ "$rc" -eq 1 ]] && grep -q "step=2" "$WORK/m.out"'
sed 's#/o/m/#/o/mother/#' "$WORK/urls" > "$WORK/urls.other"
merge_a pr-assets/t 2 "$WORK/urls.other"
check "merge: 다른 저장소의 URL 목록 거부" '[[ "$rc" -eq 1 ]] && grep -q "step=2" "$WORK/m.out" && ! grep -q "^pr " "$M_LOG"'
extra="$(printf '%s\n' leaked | git -C "$WORK/mirror" hash-object -w --stdin)"
mixed="$(printf '100644 blob %s\tsecret.txt\n' "$extra" | git -C "$WORK/mirror" mktree)"
git -C "$WORK/mirror" push -q origin "$(git -C "$WORK/mirror" commit-tree "$mixed" -p "$ORPHAN" -m mixed):refs/heads/pr-assets/t"
merge_a pr-assets/t 2 "$WORK/urls"
check "merge: 그림 폴더 밖의 파일이 섞인 브랜치는 PR 전에 멈춤" '[[ "$rc" -eq 1 ]] && grep -q "step=3" "$WORK/m.out" && ! grep -q "^pr create" "$M_LOG" && mg rev-parse -q --verify main:README.md >/dev/null && ! mg rev-parse -q --verify main:secret.txt >/dev/null'
new_mirror
M_ALLOW=false merge_a pr-assets/t 2 "$WORK/urls"
check "merge: merge commit 을 막아 둔 저장소는 PR 전에 멈춤" '[[ "$rc" -eq 1 ]] && grep -q "step=1" "$WORK/m.out" && ! grep -q "^pr " "$M_LOG"'
merge_a feature/x 2 "$WORK/urls"
check "merge: pr-assets/* 가 아닌 브랜치 거부" '[[ "$rc" -eq 2 ]]'
M_SQUASH=1 merge_a pr-assets/t 2 "$WORK/urls"
check "merge: squash 로 병합되면 조상 검증이 잡음" '[[ "$rc" -eq 1 ]] && grep -q "step=5" "$WORK/m.out" && grep -q "$ORPHAN:refs/heads/pr-assets/t" "$WORK/m.out"'

new_mirror old
merge_a pr-assets/t 2 "$WORK/urls"
check "merge: main 의 같은 경로 그림과 다르면 덮어쓰지 않고 멈춤" '[[ "$rc" -eq 1 ]] && grep -q "step=3" "$WORK/m.out" && [[ "$(mg rev-parse pr-assets/t)" == "$ORPHAN" && "$(mg show "main:$TOPIC/a.png")" == old ]]'

# ── comment.py (가짜 gh) ────────────────────────────────────────────
mkdir -p "$WORK/bin"
cat > "$WORK/bin/gh" <<'SH'
#!/usr/bin/env bash
# 가짜 gh: 호출을 기록하고, 코멘트 목록은 $FAKE_COMMENTS 파일에서 읽는다.
echo "$*" >> "$FAKE_LOG"
case "$*" in
  "repo view"*) echo "o/r" ;;
  *"/contents/"*) [[ "$*" == *exists* ]] && echo 10 || { echo "Not Found" >&2; exit 1; } ;;
  *"--paginate"*) cat "$FAKE_COMMENTS" ;;
  *"-X PATCH"*) echo "https://example.invalid/patched" ;;
  *"-X POST"*) echo "https://example.invalid/posted" ;;
  *) echo "unexpected: $*" >&2; exit 9 ;;
esac
SH
chmod +x "$WORK/bin/gh"
export FAKE_LOG="$WORK/gh.log" FAKE_COMMENTS="$WORK/comments.jsonl"
: > "$FAKE_LOG"
: > "$FAKE_COMMENTS"
printf '## 제목\n\n<img src="https://github.com/o/r/blob/abc1234/topic/exists.png?raw=true">\n' > "$WORK/body.md"
run_c() { PATH="$WORK/bin:$PATH" python3 "$SCRIPTS/comment.py" "$@"; }

run_c --number 5 --key card --body-file "$WORK/body.md" > "$WORK/c1"
check "comment: 기본은 미리 보기(게시 안 함)" '! grep -q -- "-X" "$FAKE_LOG" && grep -q "미리 보기" "$WORK/c1"'
check "comment: 숨은 표지를 맨 위에" 'grep -q "^<!-- eli5-comment:card -->" "$WORK/c1"'
run_c --number 5 --key card --body-file "$WORK/body.md" --post > "$WORK/c2"
check "comment: 처음이면 새로 닮(POST)" 'grep -q "posted" "$WORK/c2" && grep -q "X POST repos/o/r/issues/5/comments" "$FAKE_LOG"'
printf '%s\n' '{"id": 77, "html_url": "https://example.invalid/c/77", "body": "<!-- eli5-comment:card -->\nold"}' > "$FAKE_COMMENTS"
run_c --number 5 --key card --body-file "$WORK/body.md" --post > "$WORK/c3"
check "comment: 같은 key 면 고침(PATCH)" 'grep -q "patched" "$WORK/c3" && grep -q "X PATCH repos/o/r/issues/comments/77" "$FAKE_LOG"'
run_c --number 5 --key overview --body-file "$WORK/body.md" > "$WORK/c4"
check "comment: 다른 key 는 새 코멘트" 'grep -q "새로 닮" "$WORK/c4"'
printf '<img src="https://github.com/o/r/blob/abc1234/topic/missing.png?raw=true">\n' > "$WORK/body2.md"
: > "$FAKE_LOG"
if run_c --number 5 --key card --body-file "$WORK/body2.md" --post >/dev/null 2>"$WORK/c5err"; then
  not_ok "comment: 저장소에 없는 그림이면 게시 안 함"
else
  check "comment: 저장소에 없는 그림이면 게시 안 함" '! grep -q -- "-X" "$FAKE_LOG" && grep -q "missing.png" "$WORK/c5err"'
fi

for bad_url in "https://github.com/o/r/blob/PLACEHOLDER/x.png?raw=true" "https://github.com/o/r/blob/main/x.png?raw=true"; do
  printf '<img src="%s">\n' "$bad_url" > "$WORK/body3.md"
  : > "$FAKE_LOG"
  if run_c --number 5 --key card --body-file "$WORK/body3.md" >/dev/null 2>"$WORK/c6err"; then
    not_ok "comment: 고정 주소가 아닌 그림이면 미리 보기도 멈춤 ($bad_url)"
  else
    check "comment: 고정 주소가 아닌 그림이면 미리 보기도 멈춤 (${bad_url##*/blob/})" 'grep -q "고정 주소" "$WORK/c6err"'
  fi
done
printf '![그림](https://github.com/o/r/blob/abc1234/topic/missing.png?raw=true)\n' > "$WORK/body4.md"
if run_c --number 5 --key card --body-file "$WORK/body4.md" >/dev/null 2>"$WORK/c7err"; then
  not_ok "comment: 마크다운 그림도 확인"
else
  check "comment: 마크다운 그림도 확인" 'grep -q "missing.png" "$WORK/c7err"'
fi

# ── comment.py --repin ──────────────────────────────────────────────
pinned='https://github.com/o/r/blob/abc1234/docs/pr-assets/exists.png?raw=true'
printf '%s\n' "{\"id\": 78, \"html_url\": \"https://example.invalid/c/78\", \"body\": \"<!-- eli5-comment:card -->\\n<img src=\\\"$pinned\\\">\\n[원본]($pinned)\"}" > "$FAKE_COMMENTS"
: > "$FAKE_LOG"
run_c --number 5 --key card --repin 0123456789abcdef0123456789abcdef01234567 > "$WORK/r1"
check "repin: 미리 보기는 게시 안 함" '! grep -q -- "-X" "$FAKE_LOG" && grep -q "미리 보기" "$WORK/r1"'
check "repin: 모든 고정 주소의 SHA 만 바꿈" '[[ "$(grep -o "blob/0123456789abcdef0123456789abcdef01234567/docs/pr-assets/exists.png?raw=true" "$WORK/r1" | wc -l)" -eq 2 ]] && ! grep -q abc1234 "$WORK/r1"'
check "repin: 새 SHA 에서 경로 확인" 'grep -q "contents/docs/pr-assets/exists.png?ref=0123456789abcdef0123456789abcdef01234567" "$FAKE_LOG"'
run_c --number 5 --key card --repin 0123456789abcdef0123456789abcdef01234567 --post > "$WORK/r2"
check "repin: --post 면 같은 코멘트를 고침(PATCH)" 'grep -q "X PATCH repos/o/r/issues/comments/78" "$FAKE_LOG" && ! grep -q "X POST" "$FAKE_LOG"'
printf '%s\n' '{"id": 79, "html_url": "https://example.invalid/c/79", "body": "<!-- eli5-comment:card -->\n<img src=\"https://github.com/o/r/blob/abc1234/docs/pr-assets/missing.png?raw=true\">"}' > "$FAKE_COMMENTS"
: > "$FAKE_LOG"
if run_c --number 5 --key card --repin def5678 --post >/dev/null 2>"$WORK/r3err"; then
  not_ok "repin: 새 SHA 에 경로가 없으면 멈춤"
else
  check "repin: 새 SHA 에 경로가 없으면 멈춤" '! grep -q -- "-X" "$FAKE_LOG" && grep -q "def5678" "$WORK/r3err"'
fi
printf '%s\n' '{"id": 80, "html_url": "https://example.invalid/c/80", "body": "<!-- eli5-comment:card -->\n<img src=\"https://github.com/other/x/blob/abc1234/docs/pr-assets/exists.png?raw=true\">"}' > "$FAKE_COMMENTS"
: > "$FAKE_LOG"
if run_c --number 5 --key card --repin def5678 --post >/dev/null 2>"$WORK/r6err"; then
  not_ok "repin: 이 저장소 그림 주소가 없으면 멈춤"
else
  check "repin: 이 저장소 그림 주소가 없으면 멈춤" '! grep -q -- "-X" "$FAKE_LOG" && grep -q "o/r 의 커밋 고정" "$WORK/r6err"'
fi
printf '%s\n' "{\"id\": 81, \"html_url\": \"https://example.invalid/c/81\", \"body\": \"<!-- eli5-comment:card -->\\n<img src=\\\"$pinned\\\">\\n[x](https://github.com/other/x/blob/abc1234/a.py)\"}" > "$FAKE_COMMENTS"
run_c --number 5 --key card --repin def5678 > "$WORK/r7"
check "repin: 다른 저장소 주소는 그대로" 'grep -q "other/x/blob/abc1234/a.py" "$WORK/r7" && grep -q "o/r/blob/def5678/docs" "$WORK/r7"'
: > "$FAKE_COMMENTS"
if run_c --number 5 --key card --repin def5678 >/dev/null 2>"$WORK/r4err"; then
  not_ok "repin: 코멘트가 없으면 멈춤"
else
  check "repin: 코멘트가 없으면 멈춤" 'grep -q "코멘트가 없습니다" "$WORK/r4err"'
fi
for bad_sha in main HEAD abc12 "abc1234;x"; do
  if run_c --number 5 --key card --repin "$bad_sha" >/dev/null 2>"$WORK/r5err"; then
    not_ok "repin: SHA 가 아닌 값 거부 ($bad_sha)"
  else
    check "repin: SHA 가 아닌 값 거부 ($bad_sha)" 'grep -q "16진수" "$WORK/r5err"'
  fi
done
if run_c --number 5 --key card --repin def5678 --body-file "$WORK/body.md" >/dev/null 2>&1; then
  not_ok "repin: --body-file 과 함께 쓰면 거부"
else
  ok "repin: --body-file 과 함께 쓰면 거부"
fi

# ── comment.py: 표지를 인용만 한 코멘트는 카드가 아니다 (skills#17) ─────
quoted='{"id": 90, "html_url": "https://example.invalid/c/90", "body": "리뷰: 카드는 <!-- eli5-comment:card --> 로 찾는다\n<img src=\"https://github.com/o/r/blob/abc1234/docs/pr-assets/exists.png?raw=true\">"}'
printf '%s\n' "$quoted" > "$FAKE_COMMENTS"
: > "$FAKE_LOG"
run_c --number 5 --key card --body-file "$WORK/body.md" --post > "$WORK/q1"
check "quote: 인용 코멘트만 있으면 새로 닮(PATCH 안 함)" 'grep -q "X POST repos/o/r/issues/5/comments" "$FAKE_LOG" && ! grep -q "X PATCH" "$FAKE_LOG"'
printf '%s\n' "$quoted" '{"id": 91, "html_url": "https://example.invalid/c/91", "body": "\n <!-- eli5-comment:card -->\n<img src=\"https://github.com/o/r/blob/abc1234/docs/pr-assets/exists.png?raw=true\">"}' > "$FAKE_COMMENTS"
: > "$FAKE_LOG"
run_c --number 5 --key card --body-file "$WORK/body.md" --post > "$WORK/q2"
check "quote: 표지로 시작하는 코멘트만 고침" 'grep -q "X PATCH repos/o/r/issues/comments/91" "$FAKE_LOG" && ! grep -q "comments/90" "$FAKE_LOG"'
: > "$FAKE_LOG"
run_c --number 5 --key card --repin def5678 --post > "$WORK/q3"
check "quote: --repin 도 인용 코멘트는 안 건드림" 'grep -q "X PATCH repos/o/r/issues/comments/91" "$FAKE_LOG" && ! grep -q "comments/90" "$FAKE_LOG"'
printf '설명: <!-- eli5-comment:card --> 표지\n' > "$WORK/body5.md"
run_c --number 5 --key card --body-file "$WORK/body5.md" > "$WORK/q4"
check "quote: 본문 중간에 표지가 있어도 맨 위에 표지를 붙임" '[[ "$(awk '"'"'/^----$/{getline; print; exit}'"'"' "$WORK/q4")" == "<!-- eli5-comment:card -->" ]]'

# ── render_png.mjs (선택) ───────────────────────────────────────────
if ! command -v node >/dev/null 2>&1; then
  echo "skip - render: node 없음"
else
  rc=0
  node "$SCRIPTS/render_png.mjs" "$OUT" "$WORK/png" t >"$WORK/render" 2>"$WORK/render.err" || rc=$?
  if [[ "$rc" -eq 0 ]]; then
    check "render: 장마다 PNG 4장" '[[ $(find "$WORK/png" -name "t-*.png" | wc -l) -eq 4 ]]'
    check "render: 폭 1200px" '[[ $(grep -c $'"'"'\t1200x'"'"' "$WORK/render") -eq 4 ]]'
  elif [[ "$rc" -eq 3 ]]; then
    printf 'skip - render: %s\n' "$(grep -m1 MISSING "$WORK/render.err")"
  else
    not_ok "render: 예상하지 못한 실패(exit $rc): $(tail -1 "$WORK/render.err")"
  fi
fi

echo
echo "통과 $pass · 실패 $fail"
[[ "$fail" -eq 0 ]]