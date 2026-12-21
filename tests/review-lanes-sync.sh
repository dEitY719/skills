#!/usr/bin/env bash
# Drift guard for the per-PC-mode reviewer lane list (skills#34).
#
# gh-issue:issue-review-all and gh-verify:review-all ship in separate mirrors,
# so each carries its own copy of review-lanes.sh; this asserts every copy is
# byte-identical to the SSOT in gh-issue-skills/lib/. Fix a failure by
# re-copying: cp -p <SSOT> <copy>.
set -euo pipefail
cd -- "$(git -C "$(dirname -- "$0")" rev-parse --show-toplevel)"

ssot=plugins/gh-issue-skills/lib/review-lanes.sh
copies=(
    plugins/gh-issue-skills/skills/issue-review-all/lib/review-lanes.sh
    plugins/gh-verify-skills/skills/review-all/lib/review-lanes.sh
)
fail=0
[ -f "$ssot" ] || { echo "FAIL  $ssot missing"; exit 1; }
for c in "${copies[@]}"; do
    if cmp -s -- "$ssot" "$c"; then
        echo "ok    $c"
    else
        echo "FAIL  $c differs from $ssot (cp -p $ssot $c)"
        fail=1
    fi
done
# Each copy reads the mode through a vendored reader beside it; without one it
# silently falls back to the fixed default on every PC.
for c in "$ssot" "${copies[@]}"; do
    r=$(dirname -- "$c")/vendor/shell-common/util/setup_mode_read.sh
    [ -f "$r" ] || { echo "FAIL  $c has no $r"; fail=1; }
done
[ "$fail" -eq 0 ] && echo "review-lanes.sh copies in sync."
exit "$fail"
