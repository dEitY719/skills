#!/bin/sh
# Exercise the generated skeleton using a real browser when Chromium is available.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
chrome=""
for c in google-chrome google-chrome-stable chromium chromium-browser; do
  if command -v "$c" >/dev/null 2>&1; then chrome=$c; break; fi
done
[ -n "$chrome" ] || { echo '[SKIP] slides navigation: no Chromium'; exit 0; }
command -v python3 >/dev/null 2>&1 || { echo '[SKIP] slides navigation: no python3 for the local server'; exit 0; }
tmp=$(mktemp -d)
server_pid=''
trap '[ -z "$server_pid" ] || kill "$server_pid" 2>/dev/null || :; rm -rf "$tmp"' EXIT
trap 'exit 1' INT TERM HUP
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
# Serve over 127.0.0.1: snap Chromium cannot read file:// under /tmp (#10), as slides-e2e.sh does.
port=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1]); s.close()')
python3 -m http.server "$port" --bind 127.0.0.1 --directory "$tmp" >"$tmp/server.log" 2>&1 & server_pid=$!
python3 - "$port" <<'PY' || { echo '[FAIL] slides navigation: local http server did not start'; tail -n 3 "$tmp/server.log"; exit 1; }
import socket,sys,time
for _ in range(100):
    try:
        with socket.create_connection(('127.0.0.1', int(sys.argv[1])),timeout=.1): break
    except OSError: time.sleep(.05)
else: raise SystemExit('server did not start')
PY
"$chrome" --headless --no-sandbox --disable-gpu --disable-dev-shm-usage --dump-dom "http://127.0.0.1:$port/deck.html#5" > "$tmp/out" 2> "$tmp/err" || :
result=$(sed -n 's/.*data-test-result="\([^"]*\)".*/\1/p' "$tmp/out")
[ "$result" = PASS ] || { echo "[FAIL] slides navigation: ${result:-$chrome returned no test result (browser did not load the deck); its stderr:}"; tail -n 3 "$tmp/err"; exit 1; }
echo '[OK] slides navigation and #5'
