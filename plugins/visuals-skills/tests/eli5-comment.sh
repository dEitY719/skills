#!/usr/bin/env bash
# Runs the eli5-comment skill's own tests (skills/eli5-comment/tests/run-tests.sh).
# The shared workflow only discovers tests/*.sh at the plugin root, so a test
# left beside its skill never runs without this shim. Offline: the GitHub
# calls go to a fake gh, and the PNG render is skipped when playwright is absent.
set -euo pipefail
bash "$(cd "$(dirname "$0")/.." && pwd)/skills/eli5-comment/tests/run-tests.sh"
