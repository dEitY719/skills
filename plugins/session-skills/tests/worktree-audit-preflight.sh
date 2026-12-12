#!/usr/bin/env bash
set -eu
repo_dir=$(cd -- "$(dirname -- "$0")/.." && pwd)
script="$repo_dir/skills/worktree-audit/lib/preflight.sh"
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
mkdir "$tmp/checkout with space"
repo="$tmp/checkout with space"
git -C "$repo" init -q
git -C "$repo" config user.name test
git -C "$repo" config user.email test@example.invalid
printf 'original\n' > "$repo/tracked"
git -C "$repo" add tracked
git -C "$repo" commit -qm initial
bash "$script" "$repo" >/dev/null
printf 'changed\n' > "$repo/tracked"
bash "$script" "$repo" >/dev/null
git -C "$repo" add tracked
before=$(git -C "$repo" status --porcelain=v1)
if bash "$script" "$repo" >/dev/null 2>&1; then echo 'staged changes passed' >&2; exit 1; fi
[ "$before" = "$(git -C "$repo" status --porcelain=v1)" ]
git -C "$repo" restore --staged tracked
gitdir=$(git -C "$repo" rev-parse --absolute-git-dir)
touch "$gitdir/MERGE_HEAD"
if bash "$script" "$repo" >/dev/null 2>&1; then echo 'merge passed' >&2; exit 1; fi
rm "$gitdir/MERGE_HEAD"
# Linked worktrees have a distinct git directory; operation markers must still block.
git -C "$repo" worktree add -qb linked-test "$tmp/linked checkout" HEAD
linked="$tmp/linked checkout"
bash "$script" "$linked" >/dev/null
linked_marker=$(git -C "$linked" rev-parse --git-path MERGE_HEAD)
touch "$linked_marker"
if bash "$script" "$linked" >/dev/null 2>&1; then echo 'linked merge passed' >&2; exit 1; fi
rm "$linked_marker"
git -C "$repo" worktree remove "$linked"
# No commit means no trustworthy HEAD for a write workflow.
git init -q "$tmp/unborn"
if bash "$script" "$tmp/unborn" >/dev/null 2>&1; then echo 'unborn HEAD passed' >&2; exit 1; fi
# An actual conflicting merge must fail closed and preserve all conflict stages.
git -C "$repo" restore tracked
git -C "$repo" checkout -qb conflict-side
printf 'side\n' > "$repo/tracked"
git -C "$repo" commit -qam side
git -C "$repo" checkout -q -
printf 'main\n' > "$repo/tracked"
git -C "$repo" commit -qam main
if git -C "$repo" merge conflict-side >/dev/null 2>&1; then echo 'expected merge conflict' >&2; exit 1; fi
before_conflict=$(git -C "$repo" ls-files -u)
if bash "$script" "$repo" >/dev/null 2>&1; then echo 'conflicted index passed' >&2; exit 1; fi
[ "$before_conflict" = "$(git -C "$repo" ls-files -u)" ]
git -C "$repo" merge --abort
git -C "$repo" checkout -q --detach
if bash "$script" "$repo" >/dev/null 2>&1; then echo 'detached HEAD passed' >&2; exit 1; fi
printf 'worktree-audit local preflight: ok\n'
