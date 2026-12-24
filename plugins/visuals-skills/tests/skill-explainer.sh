#!/usr/bin/env bash
# Contract test for skills/skill-explainer. The skill ships no script of its
# own: its references carry a spec template, a mockup template and shell blocks
# that drive eli5-comment's build_sheets.py. So the test extracts those blocks
# and runs them -- a template the builder no longer accepts fails here, not in
# a user's session. Offline; the PNG render is skipped without playwright.
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
skill=skills/skill-explainer
label='가상 예제 — 실제 스킬 실행 결과가 아님'
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fails=0
skipped=''
ok() { printf 'ok   - %s\n' "$1"; }
bad() { printf 'FAIL - %s\n' "$1" >&2; fails=$((fails + 1)); }

# block <file> <lang>: the first fenced block of that language
block() {
  awk -v open="\`\`\`$2" '$0 == open && !n { n = 1; on = 1; next } on && /^```/ { exit } on' "$1"
}

for f in "$skill/SKILL.md" "$skill/references/"{help,targets,explain-sheet,compare-sheet,publish-flow}.md; do
  [ -f "$f" ] || { bad "$f is missing"; exit 1; }
done

# 1. The lookup block finds eli5-comment from either variable, never from cwd.
block "$skill/SKILL.md" sh > "$work/locate.sh"
# shellcheck disable=SC2016  # expands when locate.sh runs, not here
printf 'printf "%%s\\n" "$_eli5"\n' >> "$work/locate.sh"
want=$(cd skills/eli5-comment && pwd -P)
for var in CLAUDE_PLUGIN_ROOT="$root" HERMES_SKILL_DIR="$root/$skill"; do
  got=$(cd "$work" && env -u CLAUDE_PLUGIN_ROOT -u HERMES_SKILL_DIR "$var" bash locate.sh) || got=/nonexistent
  if [ -d "$got" ] && [ "$(cd "$got" && pwd -P)" = "$want" ]; then ok "lookup via ${var%%=*}"; else bad "lookup via ${var%%=*} gave '$got'"; fi
done
# shellcheck disable=SC2016  # expands in the inner bash
if err=$(env -u CLAUDE_PLUGIN_ROOT -u HERMES_SKILL_DIR bash -c '. "$1"; [ -n "$_eli5" ]' _ "$work/locate.sh" 2>&1); then
  bad "lookup resolved with neither variable set (cwd fallback?)"
else
  case "$err" in *'[FAIL] skill dir unresolved'*) ok "unset variables stop with [FAIL]" ;; *) bad "no [FAIL] line: $err" ;; esac
fi

# 2. Both spec templates build with the shipped builder.
block "$skill/references/explain-sheet.md" json > "$work/spec.json"
block "$skill/references/compare-sheet.md" json > "$work/spec-compare.json"
block "$skill/references/compare-sheet.md" html > "$work/mock.html"
block "$skill/references/compare-sheet.md" sh > "$work/verify.sh"
mkdir "$work/shots"
python3 - "$work/shots" <<'PY'
import struct, sys, zlib
w, h = 620, 400
def chunk(t, d): return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) \
    + chunk(b"IDAT", zlib.compress((b"\0" + b"\xf0" * w * 3) * h)) + chunk(b"IEND", b"")
for n in ("before", "after"):
    open(f"{sys.argv[1]}/mock-{n}.png", "wb").write(png)
PY
build=skills/eli5-comment/scripts/build_sheets.py
if python3 "$build" "$work/spec.json" "$work/explain.html" >/dev/null; then ok "explain template builds"; else bad "explain template does not build"; fi
if grep -qF '새로 생긴 단계' "$work/explain.html"; then bad "explain sheet shows the change legend with no changed step"; else ok "explain sheet has no change legend"; fi
if python3 "$build" "$work/spec-compare.json" "$work/compare.html" >/dev/null; then ok "compare template builds"; else bad "compare template does not build"; fi

# 3. Markers carry a position only, and every marker has its note.
if python3 - "$work/spec-compare.json" <<'PY'
import json, sys
c = json.load(open(sys.argv[1], encoding="utf-8"))["sheets"][0]["compare"]
ms = [m for s in ("before", "after") for m in c[s].get("markers", [])]
assert ms and all(set(m) <= {"key", "x", "y"} for m in ms), "marker carries more than key/x/y"
assert {m["key"] for m in ms} == {n["key"] for n in c["notes"]}, "marker keys and notes keys differ"
PY
then ok "markers are {key, y, x} and match compare.notes"; else bad "compare markers and notes disagree"; fi

# 4. The skill's own text check passes on a good sheet and fails on a bad one.
verify() { bash "$work/verify.sh" "$1" >/dev/null 2>&1; }
if verify "$work/compare.html"; then ok "text check passes on the template"; else bad "text check rejects the template"; fi
sed "s/$label/예제/" "$work/compare.html" > "$work/nolabel.html"
if verify "$work/nolabel.html"; then bad "text check misses a missing label"; else ok "text check catches a missing label"; fi
sed 's/data:image/data:gone/' "$work/compare.html" > "$work/oneimg.html"
if verify "$work/oneimg.html"; then bad "text check misses a missing picture"; else ok "text check catches a missing picture"; fi

# 5. The mockup template renders as two PNGs of one size.
rc=0
out=$(node skills/eli5-comment/scripts/render_png.mjs "$work/mock.html" "$work/shots" mock 2>&1) || rc=$?
case $rc in
  0)
    if [ "$(printf '%s\n' "$out" | grep -cE 'mock-(before|after)\.png')" -eq 2 ] &&
      [ "$(printf '%s\n' "$out" | sed -n 's/.*\.png\t//p' | sort -u | wc -l)" -eq 1 ]; then
      ok "mockup renders before and after at one size"
    else bad "mockup sizes differ or a side is missing: $out"; fi ;;
  3 | 127) skipped=' (mockup render skipped: no playwright, Chromium or Node)' ;;
  *) bad "mockup render failed ($rc): $out" ;;
esac

# 6. Publishing is step 6, and its reference keeps the decisions that were once
#    re-made on every run: which repo, which merge strategy, how to verify.
if grep -q '^### 6\. 게시' "$skill/SKILL.md" && grep -qF '(references/publish-flow.md)' "$skill/SKILL.md" &&
  ! grep -qF -- '- **GitHub 게시.**' "$skill/SKILL.md"; then ok "publish is step 6, not a ban"; else bad "SKILL.md lacks step 6 or still bans publishing"; fi
flow=$skill/references/publish-flow.md
for want in '**미러 저장소**' '**모노레포**' 'merge_assets.sh' '--allow-unrelated-histories' 'merge-base --is-ancestor' '?ref=<커밋>' '2N+1' '404'; do
  if grep -qF -- "$want" "$flow"; then ok "publish-flow states $want"; else bad "publish-flow.md lost '$want'"; fi
done
while read -r s; do
  if [ -f "skills/eli5-comment/scripts/$s" ]; then ok "publish-flow script $s exists"; else bad "publish-flow.md names a missing script: $s"; fi
done < <(grep -oE 'scripts/[a-z_]+\.(sh|py)' "$flow" | sed 's#.*/##' | sort -u)

[ "$fails" -eq 0 ] || { printf '[FAIL] skill-explainer: %d check(s) failed\n' "$fails" >&2; exit 1; }
printf '[OK] skill-explainer%s\n' "$skipped"
