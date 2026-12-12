#!/bin/sh
# Regression test for lib/render-check.mjs (#55). POSIX sh, like the other
# tests here. The CI runner has no global playwright, so the part that must
# always pass is the "missing" path: exit 3, the install guidance, and no
# install attempt. Where a global playwright with Chromium IS reachable, the
# real checks also run on self-contained viz and deck fixtures (no network
# needed), plus two that point at a port Chromium blocks to exercise the network skip.
# Discovered by the reusable skill-check workflow's tests/*.sh convention.
set -eu
root="$(cd "$(dirname "$0")/.." && pwd)"
checker="$root/lib/render-check.mjs"
if ! command -v node >/dev/null 2>&1; then
  printf '[SKIP] render-check: no node binary\n'
  exit 0
fi
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fails=0
ok() { printf '[OK] render-check: %s\n' "$1"; }
bad() { printf '[FAIL] render-check: %s\n' "$1" >&2; fails=$((fails + 1)); }
# expect <label> <want-rc> <want-substring|-> <args...>
expect() {
  label=$1 want=$2 grepfor=$3
  shift 3
  rc=0
  out=$("$@" 2>&1) || rc=$?
  if [ "$rc" -ne "$want" ]; then
    bad "$label: exit $rc, expected $want"
  elif [ "$grepfor" != - ] && ! printf '%s\n' "$out" | grep -qF -- "$grepfor"; then
    bad "$label: output lacks '$grepfor'"
  else
    ok "$label"
  fi
}

cat >"$tmp/good.html" <<'HTML'
<!DOCTYPE html>
<html lang="en" class="theme-dark"><head><meta charset="utf-8"><style>
html.theme-dark { --bg: #030712; --text: #f9fafb; }
html.theme-light { --bg: #f8fafc; --text: #0f172a; }
body { margin: 0; background: var(--bg); color: var(--text); }
section { padding: 48px 24px; }
</style></head><body><main id="main-content">
<section><h1>One</h1></section><section><p>Two</p></section>
</main><script>
var current = 'dark';
function cycleTheme() { current = current === 'dark' ? 'light' : 'dark'; document.documentElement.className = 'theme-' + current; }
</script></body></html>
HTML
# The same page broken twice: a 600px block that overflows a 375px phone,
# and an error on load.
sed -e 's|<p>Two</p>|<div style="width:600px">Two</div>|' \
    -e 's|^var current|console.error("boom"); var current|' "$tmp/good.html" >"$tmp/bad.html"

# A complete presentation deck and a broken canvas variant.
cp "$root/docs/skill-output/slides-deck.html" "$tmp/deck.html"
sed 's/width: 1280px; height: 720px; padding/width: 900px; height: 720px; padding/' "$tmp/deck.html" >"$tmp/deck-bad.html"
# An external script on port 9, which Chromium blocks as unsafe (ERR_UNSAFE_PORT):
# the environment, not the page, failed.
sed 's|</body>|<script src="https://127.0.0.1:9/x.js"></script></body>|' "$tmp/good.html" >"$tmp/offline.html"
# The same failure, but only once the checks resize the viewport - after the
# load-time network check has already passed (#59).
sed 's|</body>|<script>addEventListener("resize", function () { if (window.lateDone) return; window.lateDone = 1; new Image().src = "https://127.0.0.1:9/late.png"; });</script></body>|' \
    "$tmp/good.html" >"$tmp/late-offline.html"
# ... and that late failure must not hide a real overflow FAIL as a skip.
sed 's|<p>Two</p>|<div style="width:600px">Two</div>|' "$tmp/late-offline.html" >"$tmp/late-offline-bad.html"
# ... nor a console error of the page's own.
sed 's|^var current|console.error("boom"); var current|' "$tmp/late-offline.html" >"$tmp/late-offline-boom.html"
# A responsive page whose body happens to measure a poster size at 1440px
# (max-width 1100px, 1300px tall) must still get the 375/768 checks (#59) ...
sed -e 's|</style>|body { max-width: 1100px; margin: 0 auto; height: 1300px; }</style>|' \
    -e 's|<p>Two</p>|<div style="width:600px">Two</div>|' "$tmp/good.html" >"$tmp/responsive.html"
# ... while a real fixed-size poster stays exempt below its own width.
sed 's|</style>|body { width: 1080px; height: 1080px; }</style>|' "$tmp/good.html" >"$tmp/poster.html"

expect "no arguments exits 2" 2 usage node "$checker"
expect "bad profile exits 2" 2 usage node "$checker" --profile bogus "$tmp/good.html"
expect "missing file exits 2" 2 "cannot read file" node "$checker" --profile viz "$tmp/nope.html"

# An empty global prefix: nothing to find, so exit 3 with the guidance, and
# the prefix must still be empty afterwards (no install was attempted).
mkdir "$tmp/prefix"
rc=0
env npm_config_prefix="$tmp/prefix" node "$checker" --profile viz "$tmp/good.html" >"$tmp/miss" 2>&1 || rc=$?
if [ "$rc" -eq 3 ]; then ok "no global playwright exits 3"; else bad "no global playwright: exit $rc, expected 3"; fi
for want in "[MISSING] global playwright" "npx playwright install chromium"; do
  if grep -qF -- "$want" "$tmp/miss"; then ok "guidance has '$want'"; else bad "guidance lacks '$want'"; fi
done
if [ -z "$(ls -A "$tmp/prefix")" ]; then ok "nothing installed into the prefix"; else bad "the checker wrote into the global prefix"; fi

rc=0
node "$checker" --profile viz "$tmp/good.html" >"$tmp/out" 2>&1 || rc=$?
if [ "$rc" -eq 3 ]; then
  printf '[SKIP] render-check: real checks - no global playwright/Chromium here\n'
else
  if [ "$rc" -eq 0 ]; then ok "clean fixture passes"; else bad "clean fixture: exit $rc"; cat "$tmp/out" >&2; fi
  rc=0
  node "$checker" --profile viz "$tmp/bad.html" >"$tmp/out" 2>&1 || rc=$?
  if [ "$rc" -eq 1 ]; then ok "broken fixture exits 1"; else bad "broken fixture: exit $rc, expected 1"; fi
  for want in "[FAIL] no-overflow-375" "[FAIL] zero-console-errors"; do
    if grep -qF -- "$want" "$tmp/out"; then ok "caught: $want"; else bad "broken fixture output lacks '$want'"; fi
  done
  # Two touching, unpadded sections: the fallback must not pass them vacuously.
  sed 's|section { padding: 48px 24px; }|section { padding: 0; }|' "$tmp/good.html" >"$tmp/flush.html"
  expect "touching sections caught" 1 "[FAIL] section-spacing" node "$checker" --profile viz "$tmp/flush.html"
  expect "clean deck passes" 0 "[OK] render-check deck" node "$checker" --profile deck "$tmp/deck.html"
  rc=0
  node "$checker" --profile deck "$tmp/deck-bad.html" >"$tmp/out" 2>&1 || rc=$?
  if [ "$rc" -eq 1 ]; then ok "broken deck exits 1"; else bad "broken deck: exit $rc, expected 1"; fi
  if grep -qF '[FAIL] canvas-and-visible-slide' "$tmp/out"; then ok "broken canvas caught"; else bad "broken canvas was not reported"; fi
  expect "unreachable external resource skips" 3 "[SKIP] network: 1 external request(s) failed, first: https://127.0.0.1:9/x.js" \
    node "$checker" --profile viz "$tmp/offline.html"
  expect "external resource failing during the checks skips" 3 "[SKIP] network: 1 external request(s) failed, first: https://127.0.0.1:9/late.png" \
    node "$checker" --profile viz "$tmp/late-offline.html"
  rc=0
  node "$checker" --profile viz "$tmp/late-offline-bad.html" >"$tmp/out" 2>&1 || rc=$?
  if [ "$rc" -eq 1 ]; then ok "late network failure keeps a real FAIL"; else bad "late network failure + overflow: exit $rc, expected 1"; fi
  for want in "[FAIL] no-overflow-375" "[OK] zero-console-errors" "[NOTE] network: 1 external request(s) failed during the checks"; do
    if grep -qF -- "$want" "$tmp/out"; then ok "late failure output has '$want'"; else bad "late failure output lacks '$want'"; fi
  done
  expect "late network failure keeps a page console error" 1 "[FAIL] zero-console-errors: 1 error(s): boom" \
    node "$checker" --profile viz "$tmp/late-offline-boom.html"
  expect "responsive page is not a poster" 1 "[FAIL] no-overflow-375" node "$checker" --profile viz "$tmp/responsive.html"
  expect "fixed poster exempt below its width" 0 "[SKIP] no-overflow-375: fixed 1080px poster" \
    node "$checker" --profile viz "$tmp/poster.html"
fi
[ "$fails" -eq 0 ]
