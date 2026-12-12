#!/bin/sh
# Fails when a vendored copy of a shared lib/ helper drifts from its source.
# The copies exist so a single-skill install (Hermes tap, `npx skills add`)
# still carries the helpers (#41, authoring-skills Check 17). Edit the file
# under lib/, then re-copy it over every path listed here.
# Discovered by the reusable skill-check workflow's tests/*.sh convention.
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
fails=0
# Listed, not globbed: a deleted copy must fail, not silently shrink the loop.
for copy in skills/visualize/lib/vendor/verify-html.sh \
            skills/slides/lib/vendor/verify-html.sh \
            skills/visualize/lib/vendor/render-check.mjs \
            skills/slides/lib/vendor/render-check.mjs; do
  src="lib/${copy##*/}"
  if cmp -s "$root/$src" "$root/$copy"; then
    printf '[OK] %s matches %s\n' "$copy" "$src"
  else
    printf '[FAIL] %s differs from %s (or is missing) — cp %s %s\n' "$copy" "$src" "$src" "$copy" >&2
    fails=$((fails + 1))
  fi
done
[ "$fails" -eq 0 ]
