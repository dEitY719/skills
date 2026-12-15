#!/bin/sh
# Exercise the generated skeleton using a real browser when Chromium is available.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
chrome=""
for c in google-chrome google-chrome-stable chromium chromium-browser; do
  if command -v "$c" >/dev/null 2>&1; then chrome=$c; break; fi
done
[ -n "$chrome" ] || { echo '[SKIP] slides navigation: no Chromium'; exit 0; }
dirs=""
trap 'rm -rf $dirs' EXIT
trap 'exit 1' INT TERM HUP
# Load a trivial page from $1; Chromium stderr lands in $1/probe.err.
probe() {
  printf '<body>DECK-PROBE-OK</body>' > "$1/probe.html"
  "$chrome" --headless --no-sandbox --disable-gpu --disable-dev-shm-usage --dump-dom "file://$1/probe.html" > "$1/probe.out" 2> "$1/probe.err" || :
  grep -q 'DECK-PROBE-OK' "$1/probe.out"
}
tmp=$(mktemp -d); dirs=$tmp; home_tmp=""; readable=1
# Snap Chromium cannot read /tmp or hidden dirs under $HOME, so retry in a visible $HOME dir (#10).
if ! probe "$tmp"; then
  readable=0
  if [ -n "${HOME:-}" ] && home_tmp=$(mktemp -d "$HOME/scroll-deck-nav.XXXXXX" 2>/dev/null); then
    dirs="$dirs $home_tmp"
    if probe "$home_tmp"; then tmp=$home_tmp; readable=1; fi
  fi
fi
[ "$readable" = 1 ] || {
  echo "[FAIL] slides navigation: $chrome could not load a probe page from $tmp${home_tmp:+ or $home_tmp} (snap Chromium reads only visible dirs under \$HOME); its stderr:"
  tail -n 3 "${home_tmp:-$tmp}/probe.err"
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
