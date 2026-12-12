#!/usr/bin/env bash
set -eu
repo_dir=$(cd -- "$(dirname -- "$0")/.." && pwd)
python3 "$repo_dir/tests/worktree-audit-decision.py"
