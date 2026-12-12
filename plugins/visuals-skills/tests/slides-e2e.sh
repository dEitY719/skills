#!/bin/sh
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
server_pid=''
trap '[ -z "$server_pid" ] || kill "$server_pid" 2>/dev/null || :; rm -rf "$tmp"' EXIT
python3 - "$root" <<'PY'
import re, sys
from pathlib import Path
root=Path(sys.argv[1]); source=(root/'skills/slides/evals/files/presentation-contract.md').read_text(); deck=(root/'docs/skill-output/slides-deck.html').read_text()
for line in source.splitlines():
    if not re.match(r'^\d+\. ', line): continue
    fact, evidence = re.sub(r'^\d+\. ', '', line).split(' Evidence: ',1)
    assert fact in deck, f'missing fact: {fact}'
    assert 'Evidence: '+evidence in deck, f'missing evidence: {evidence}'
print('[OK] detail: all 10 source facts and evidence preserved')
PY
chrome=''
for c in google-chrome google-chrome-stable chromium chromium-browser; do if command -v "$c" >/dev/null 2>&1; then chrome=$c; break; fi; done
[ -n "$chrome" ] || { echo '[SKIP] static iframe: browser unavailable'; exit 0; }
cp "$root/docs/skill-output/slides-deck.html" "$tmp/deck.html"
cat > "$tmp/index.html" <<'HTML'
<!doctype html><html><body><div style="width:640px;height:360px;overflow:hidden"><iframe id="five" src="deck.html#5" style="width:1280px;height:720px;border:0;transform:scale(.5);transform-origin:top left"></iframe></div><iframe id="first" src="deck.html" style="width:1280px;height:720px"></iframe>
<script>
function verify() {
  var frame = document.querySelector('#five'), first = document.querySelector('#first');
  if (!frame.contentDocument.querySelector('.slide') || !first.contentDocument.querySelector('.slide')) return;
  var doc = frame.contentDocument, slides = [...doc.querySelectorAll('.slide')];
  var firstSlides = [...first.contentDocument.querySelectorAll('.slide')];
  var firstVisible = firstSlides.filter(s => getComputedStyle(s).display !== 'none');
  var visible = slides.filter(s => getComputedStyle(s).display !== 'none');
  var rect = frame.getBoundingClientRect();
  document.body.dataset.testResult = slides.length === 10 && visible.length === 1 && visible[0].id === 'slide-5' && firstVisible.length === 1 && firstVisible[0].id === 'slide-1' && rect.width === 640 && rect.height === 360 && visible[0].offsetWidth === 1280 ? 'PASS' : 'FAIL';
}
document.querySelector('#five').addEventListener('load', verify);
document.querySelector('#first').addEventListener('load', verify);
</script></body></html>
HTML
port=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1]); s.close()')
python3 -m http.server "$port" --bind 127.0.0.1 --directory "$tmp" >"$tmp/server.log" 2>&1 & server_pid=$!
python3 - "$port" <<'PY'
import socket,sys,time
for _ in range(100):
    try:
        with socket.create_connection(('127.0.0.1', int(sys.argv[1])),timeout=.1): break
    except OSError: time.sleep(.05)
else: raise SystemExit('server did not start')
PY
"$chrome" --headless --no-sandbox --disable-gpu --disable-dev-shm-usage --virtual-time-budget=3000 --dump-dom "http://127.0.0.1:$port/" >"$tmp/out" 2>/dev/null
grep -q 'data-test-result="PASS"' "$tmp/out" || { echo '[FAIL] static iframe preview'; exit 1; }
echo '[OK] static iframe 640x360 preview and #5'
