#!/bin/sh
# Exercise the generated skeleton using a real browser when Chromium is available.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
chrome=""
for c in google-chrome google-chrome-stable chromium chromium-browser; do
  if command -v "$c" >/dev/null 2>&1; then chrome=$c; break; fi
done
[ -n "$chrome" ] || { echo '[SKIP] slides navigation: no Chromium'; exit 0; }
# Snap Chromium cannot read /tmp, so keep fixtures under $HOME when it is writable (#10).
tmp=$({ [ -n "${HOME:-}" ] && mkdir -p "$HOME/.cache" && mktemp -d "$HOME/.cache/scroll-deck-nav.XXXXXX"; } 2>/dev/null || mktemp -d)
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' INT TERM HUP
printf '<body>DECK-PROBE-OK</body>' > "$tmp/probe.html"
"$chrome" --headless --no-sandbox --disable-gpu --disable-dev-shm-usage --dump-dom "file://$tmp/probe.html" > "$tmp/probe.out" 2> "$tmp/probe.err" || :
grep -q 'DECK-PROBE-OK' "$tmp/probe.out" || {
  echo "[FAIL] slides navigation: $chrome cannot read file://$tmp (snap confinement? point HOME or TMPDIR at a dir it can read)"
  tail -n 3 "$tmp/probe.err"
  exit 1
}
awk '/^```html/ {on=1; next} /^```/ {on=0} on {if (/YOUR SLIDES HERE/) {for(i=1;i<=5;i++) printf "<section class=\"slide\" id=\"s%d\"><h2>Slide %d</h2></section>\n",i,i; next} print}' "$root/skills/slides/references/deck-skeleton.md" > "$tmp/deck.html"
cat >> "$tmp/deck.html" <<'HTML'
<script>
window.addEventListener('load', function () {
  var s = Array.from(document.querySelectorAll('.slide'));
  var errors = [];
  function test(name, ok) { if (!ok) errors.push(name); }
  function visible(i) { return s.filter(x => getComputedStyle(x).display !== 'none')[0] === s[i]; }
  test('hash', visible(4));
  document.dispatchEvent(new KeyboardEvent('keydown', {key:'Home', bubbles:true}));
  test('home', visible(0));
  document.dispatchEvent(new KeyboardEvent('keydown', {key:'ArrowRight', bubbles:true}));
  test('right', visible(1));
  s[1].click(); test('content click', visible(1));
  document.querySelector('[data-deck-next]').click(); test('next', visible(2));
  var button = document.querySelector('[data-deck-next]'); button.focus(); button.dispatchEvent(new KeyboardEvent('keydown', {key:'ArrowRight', bubbles:true})); test('focused button right', visible(3));
  var toc = document.querySelector('[data-deck-toc]'); toc.focus(); toc.dispatchEvent(new KeyboardEvent('keydown', {key:'PageUp', bubbles:true})); test('focused select page up', visible(2));
  document.querySelector('[data-deck-prev]').click(); test('prev', visible(1));
  document.body.dataset.testResult = errors.length ? errors.join(',') : 'PASS';
});
</script>
HTML
"$chrome" --headless --no-sandbox --disable-gpu --disable-dev-shm-usage --dump-dom "file://$tmp/deck.html#5" > "$tmp/out" 2> "$tmp/err" || :
result=$(sed -n 's/.*data-test-result="\([^"]*\)".*/\1/p' "$tmp/out")
[ "$result" = PASS ] || { echo "[FAIL] slides navigation: ${result:-no test result in DOM} (deck-skeleton navigation)"; tail -n 3 "$tmp/err"; exit 1; }
echo '[OK] slides navigation and #5'
