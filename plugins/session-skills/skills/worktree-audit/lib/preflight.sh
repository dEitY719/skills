#!/usr/bin/env bash
# Read-only local write gate. It does not judge content or remote/PR scope.
set -eu
export GIT_OPTIONAL_LOCKS=0
if [ "$#" -ne 1 ] || [ ! -d "$1" ]; then
  printf 'BLOCKED: expected one checkout directory\n' >&2
  exit 1
fi
root=$(git -C "$1" rev-parse --show-toplevel 2>/dev/null) || {
  printf 'BLOCKED: path is not a checkout\n' >&2; exit 1;
}
branch=$(git -C "$root" symbolic-ref -q --short HEAD) || {
  printf 'BLOCKED: detached HEAD\n' >&2; exit 1;
}
git -C "$root" rev-parse --verify HEAD >/dev/null 2>&1 || {
  printf 'BLOCKED: no HEAD\n' >&2; exit 1;
}
for marker in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD REBASE_HEAD rebase-merge rebase-apply BISECT_LOG sequencer index.lock HEAD.lock; do
  path=$(git -C "$root" rev-parse --git-path "$marker")
  case "$path" in /*) ;; *) path="$root/$path" ;; esac
  if [ -e "$path" ]; then
    printf 'BLOCKED: operation in progress (%s)\n' "$marker" >&2
    exit 1
  fi
done
if ! git -C "$root" diff --quiet --cached --ignore-submodules=none --; then
  printf 'BLOCKED: index has staged or unmerged changes\n' >&2
  exit 1
fi
printf 'OK: local write preflight passed\n'
printf 'checkout=%s\nbranch=%s\n' "$root" "$branch"
