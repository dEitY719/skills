#!/usr/bin/env bash
# skills/sync-conflict/lib/survey.sh — Step 1 survey helper.
#
# Usage:
#   bash skills/sync-conflict/lib/survey.sh [repo-path]
#
# Prints a one-shot survey of an in-progress merge so the agent does not have
# to compose the git calls itself:
#   - MERGE_HEAD commit (sha + subject) and MERGE_MSG first line (which remote
#     merge stopped)
#   - unmerged files grouped by status (UU/AA/DU/AU)
#   - remotes (for the Step 5 issue-host decision)
#   - conflict-prevention SSOT hint when a known candidate file exists
#
# Exits 0 always (a missing MERGE_HEAD is information, not an error); exits 1
# only when the target is not a git repo.
set -u

target="${1:-.}"
cd "$target" 2>/dev/null || { echo "[FAIL] not a directory: $target" >&2; exit 1; }
git rev-parse --is-inside-work-tree >/dev/null 2>&1 \
    || { echo "[FAIL] not a git repo: $target" >&2; exit 1; }

if git rev-parse -q --verify MERGE_HEAD >/dev/null 2>&1; then
    echo "== merge in progress =="
    git log --oneline -1 MERGE_HEAD
    msgfile="$(git rev-parse --git-dir)/MERGE_MSG"
    [ -f "$msgfile" ] && echo "merge-msg: $(head -1 "$msgfile")"
else
    echo "== no merge in progress (MERGE_HEAD absent) =="
fi

echo "== unmerged files =="
count=0
while IFS= read -r line; do
    status="${line:0:2}"
    case "$status" in
        UU|AA|DU|AU|UD|UA|DD) printf '%s %s\n' "$status" "${line:3}"; count=$((count+1)) ;;
    esac
done < <(git status --short)
[ "$count" -eq 0 ] && echo "(none)"

echo "== remotes =="
git remote -v | sort -u

echo "== conflict-prevention SSOT candidates =="
for f in git/doc/README.md docs/team-git.md CONTRIBUTING.md; do
    [ -f "$f" ] && echo "$f"
done
exit 0
