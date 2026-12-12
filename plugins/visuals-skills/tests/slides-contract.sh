#!/usr/bin/env bash
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/deck.html" <<'HTML'
<!doctype html><html><head><style>
html,body{margin:0;overflow:hidden}.slide{width:1280px;height:720px}
@media print {.slide {break-after: page}}
</style></head><body><section class="slide" id="one"><h1>One</h1></section>
<section class="slide" id="two"><h2>Two</h2></section><script>location.hash</script></body></html>
HTML
bash "$root/lib/verify-html.sh" --profile deck "$tmp/deck.html" > "$tmp/out" || { cat "$tmp/out"; exit 1; }
sed 's/id="two"/id="one"/' "$tmp/deck.html" > "$tmp/duplicate.html"
if bash "$root/lib/verify-html.sh" --profile deck "$tmp/duplicate.html" >/dev/null; then echo '[FAIL] duplicate IDs accepted'; exit 1; fi
sed 's|</head>|<script src="https://example.com/a.js"></script></head>|' "$tmp/deck.html" > "$tmp/external.html"
if bash "$root/lib/verify-html.sh" --profile deck "$tmp/external.html" >/dev/null; then echo '[FAIL] external resource accepted'; exit 1; fi
sed 's|</head>|<link rel="stylesheet" href="local.css"></head>|' "$tmp/deck.html" > "$tmp/local.html"
if bash "$root/lib/verify-html.sh" --profile deck "$tmp/local.html" >/dev/null; then echo '[FAIL] local dependency accepted'; exit 1; fi
sed 's|</style>|.x{background:url("local.png")}</style>|' "$tmp/deck.html" > "$tmp/css-resource.html"
if bash "$root/lib/verify-html.sh" --profile deck "$tmp/css-resource.html" >/dev/null; then echo '[FAIL] CSS dependency accepted'; exit 1; fi
sed 's/width:1280px/width:640px/' "$tmp/deck.html" > "$tmp/width.html"
if bash "$root/lib/verify-html.sh" --profile deck "$tmp/width.html" >/dev/null; then echo '[FAIL] invalid width accepted'; exit 1; fi
printf '[OK] slides contract\n'
