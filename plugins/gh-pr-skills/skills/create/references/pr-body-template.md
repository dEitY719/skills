# PR Body Template — for gh-pr:create skill

Use this template when drafting the title and body in Step 4 of the `gh-pr:create` skill.

## Title Rules

- Under 70 characters.
- Imperative mood (e.g., "Add", "Fix", "Refactor").
- Match the commit style of the repo (scan recent commits/PRs).
- Do NOT stuff details into the title — they belong in the body.

## Body Template

Language: match the repo. Use Korean if existing commits are Korean.

```markdown
## Summary
- <1–3 bullets covering the whole PR, not just HEAD>

## Changes
- <commit-scope 1>: <what changed and why>
- <commit-scope 2>: <...>
<one bullet per meaningful commit or logical group>

## Verification Evidence (같은 SHA)
HEAD SHA: `<HEAD_SHA>`

AC 매핑:
- AC-1 → <구현 위치/방법>

검증 (모두 위 HEAD SHA 기준):
- [ ] 자동 게이트: `<저장소의 lint/test 게이트 커맨드>` — <결과>
- [ ] 수동: <concrete manual check>
- [ ] docs: <갱신한 문서>

> 미실행(UNKNOWN)은 PASS가 아니다. push로 SHA가 바뀌면 이전 증거는 STALE — 재실행 후 갱신한다.

## Related
Closes #<N>
```

### Verification Evidence rules

- `<HEAD_SHA>` is `git rev-parse HEAD` captured in Step 4, when the body is
  drafted — the commit this PR is created at. Substitute it into the `$BODY`
  file and refuse to continue while the placeholder survives:

  ```bash
  HEAD_SHA=$(git rev-parse HEAD)
  sed -i.bak "s/<HEAD_SHA>/$HEAD_SHA/" "$BODY" && rm -f "$BODY.bak"
  ! grep -q '<HEAD_SHA>' "$BODY" || { echo '[FAIL] <HEAD_SHA> left in PR body' >&2; exit 1; }
  ```

- AC 매핑: read the linked issue first —
  `GH_HOST="$TARGET_HOST" gh issue view <N> --repo "$GH_REPO" --json body -q .body` —
  and write one `AC-<n> → <where/how>` line per AC-ID in its
  `수용 기준 (Acceptance Criteria)`; never reconstruct AC-IDs from memory. An issue without AC-IDs (or no issue)
  gets one line per main change instead (`<change> → <where>`).
- Gate command: scan the repo's own convention (AGENTS.md / CLAUDE.md / CI
  workflow / task runner) and write that command — never hardcode one repo's
  command here, same "match the repo" rule as the title.
- Check a box (`- [x]`) only for a check actually run at `<HEAD_SHA>` and
  passed. A check not run stays `- [ ]` with `UNKNOWN` as its result.
- A run on a tree with uncommitted changes to tracked files is not evidence
  for `<HEAD_SHA>`: leave its box unchecked.
- The Step 4.5 lint guard runs after this draft. Once it passes, update the
  `자동 게이트` line before Step 5 with the commands it actually ran. Its exit 0
  also covers skips and bypasses, which stay `UNKNOWN`.
- Drop the `docs:` line when the PR touches no docs.

### Related footer rules

- When Step 3 resolved an issue number AND the PR fully addresses it,
  `Closes #<N>` is **mandatory** — not optional. The dotfiles
  Project board relies on this keyword to move the Issue card to
  `Done` on merge (see `docs/.ssot/github-project-board.md`).
  Omitting it means the Issue stays open and the card never reaches
  `Done`.
- For bug-fix PRs, `Fixes #<N>` is also acceptable.
- **Forbidden keywords**: `Refs`, `Resolves`, `See`, `References` — the skill
  must never generate these. `Refs` / `See` / `References` do not trigger
  GitHub auto-close, and `Resolves` violates the AgentToolbox policy. To
  express partial progress, omit the footer and mention `(part of #N)`
  inline in the body instead (issue dEitY719/dotfiles#392).
- Omit the `## Related` section entirely only when no issue number
  is known.

### Stacked-PR `Depends on` insertion

When Step 1a set `PARENT_PR` (auto-detected from a single ancestor
open PR), insert a `Depends on #<PARENT_PR>` line into the
`## Related` section, alongside `Closes #<N>` / `Refs #<N>` if any:

```markdown
## Related
Closes #42
Depends on #201
```

Rules:

- The line is added **only** when `PARENT_PR` is non-empty. `--no-stack`,
  `--base <branch>`, and the no-signal solo path all leave it empty.
- Order: any `Closes` / `Refs` line first, then `Depends on`. GitHub
  rendering treats both as cross-references; the order is conventional.
- Never mutate the parent PR's body to add a back-reference. Cross-PR
  rollup is the downstream repo's job (e.g. AgentToolbox's
  `stacked-closes-rollup.yml` workflow harvests `Depends on` lines).
- If `## Related` would otherwise be omitted (no issue link), still add
  the section with just the `Depends on` line:

  ```markdown
  ## Related
  Depends on #201
  ```

## Create Command

Write the body to a unique temp file via `mktemp` (avoids concurrent-run
collisions), then run:

```bash
BODY=$(mktemp) && trap 'rm -f "$BODY"' EXIT
# ... write the drafted body to "$BODY" ...
GH_HOST="$TARGET_HOST" gh pr create \
  --repo "$GH_REPO" \
  --base "$BASE_BRANCH" \
  --title "<title>" \
  --body-file "$BODY" \
  --assignee @me
```

`GH_HOST` + `--repo` are the pair Step 1a-0 bound from `$REMOTE`'s URL
(`origin` by default, dEitY719/dotfiles#1405). Both
are mandatory — a bare `gh pr create` follows gh CLI's own
`gh repo set-default`, which on a dual-host login opens the PR against the
wrong GitHub server (dEitY719/dotfiles#1403).

`$BASE_BRANCH` is bound by Step 1a (`references/stacked-pr.md`); it is
either the repo default branch or — when stacking — a parent PR's
head ref / a user-supplied `--base` value.

`--assignee @me` is always applied — the skill self-assigns every PR.

Do NOT set `--draft` or `--reviewer` unless the user explicitly asked.

## Label Derivation

Labels are applied **after** `gh pr create` via the
`_gh_pr_edit_safe_label` wrapper (sourced from
`shell-common/lib/gh_pr_edit_safe.sh`), because:

1. The label set must be validated against the repo's existing labels first
   (creating labels on the fly is forbidden).
2. A bare `gh pr edit --add-label` call exits 1 with a `Projects (classic)
   is being deprecated` GraphQL warning on repos that still have a classic
   project board attached, silently dropping every label. The wrapper
   detects that warning and falls back to the REST endpoint, which is
   GraphQL-free. See issue dEitY719/dotfiles#326.

### Mapping from Conventional Commits

Scan `git log <base>..HEAD --format=%s` and collect types from each subject:

| Commit type | Candidate label     |
|-------------|---------------------|
| `feat`      | `feat`              |
| `fix`       | `fix`               |
| `docs`      | `docs`              |
| `refactor`  | `refactor`          |
| `style`     | `style`             |
| `perf`      | `feat`              |
| `test`      | `test`              |
| `chore`     | `chore`             |
| `ci`        | `ci`                |
| `build`     | `chore`             |

Multiple commit types → multiple candidate labels (dedup first).

### Judgment-based additions

Add scope labels that match the PR's actual footprint, e.g.:

- `claude/skills/**` changes → `skill`
- `docs/**` or `**/*.md` only → `docs`
- Changes under a specific package → that package's label if one exists

Use judgment; do not stretch — a label should meaningfully describe the PR.

### Safe application loop

Labels that don't already exist in the repo **must be skipped silently** —
never create new labels. The `_gh_pr_edit_safe_label` wrapper enforces this
even on the REST fallback path: it re-checks `gh label list` before POST.

```bash
_SC="${SHELL_COMMON:-$HOME/dotfiles/shell-common}"                                   # tier 1
if [ ! -f "$_SC/lib/gh_pr_edit_safe.sh" ]; then
    [ -n "${CLAUDE_PLUGIN_ROOT:-}" ] || {                                            # tier 5
        printf '[gh-pr:create] no shell-common under %s, and CLAUDE_PLUGIN_ROOT is unset. On Claude Code this is a broken install; on any other harness export CLAUDE_PLUGIN_ROOT=<plugin dir> first.\n' \
            "$_SC" >&2
        return 1 2>/dev/null || exit 1
    }
    _SC="$CLAUDE_PLUGIN_ROOT/lib/vendor/shell-common"                                # tier 2
fi
unset -f _gh_pr_edit_safe_label 2>/dev/null || :
unalias _gh_pr_edit_safe_label 2>/dev/null || :
export SHELL_COMMON="$_SC"                                                           # before the load
[ -f "$_SC/lib/gh_pr_edit_safe.sh" ] && . "$_SC/lib/gh_pr_edit_safe.sh"
[ "$(command -v _gh_pr_edit_safe_label 2>/dev/null)" = _gh_pr_edit_safe_label ] || { # tier 5
    unset SHELL_COMMON
    printf '[gh-pr:create] %s did not load a usable shell-common. On Claude Code this is a broken install; on any other harness export CLAUDE_PLUGIN_ROOT=<plugin dir> first.\n' \
        "$_SC" >&2
    return 1 2>/dev/null || exit 1
}

EXISTING=$(GH_HOST="$TARGET_HOST" gh label list --repo "$GH_REPO" \
    --limit 200 --json name -q '.[].name')
PR_NUMBER=<the number gh pr create printed>

for LABEL in <candidate-list>; do
  if printf '%s\n' "$EXISTING" | grep -Fxq "$LABEL"; then
    _gh_pr_edit_safe_label "$PR_NUMBER" "$LABEL" --repo "$GH_REPO"
  fi
done
```

`GH_REPO` is `owner/repo` (e.g. `dEitY719/dotfiles`), bound in Step 1a-0 from
`$REMOTE`'s URL (`origin` by default, dEitY719/dotfiles#1405) together with `TARGET_HOST`. If it is somehow unset,
re-resolve it from that same URL via `_gh_parse_owner_repo_url` — not via a
bare `gh repo view --json nameWithOwner`, which reads gh CLI's default repo
and can name a different host's repo entirely (dEitY719/dotfiles#1403). `_gh_pr_edit_safe_label`
calls `gh` internally and inherits the exported `GH_HOST`.

Report the applied labels (and skipped ones, if any) alongside the PR URL
in Step 7.

## Commit coverage and issue precedence

Steps 2-3 of `SKILL.md` apply these rules before the body below is drafted.

The PR body must reflect **every commit** in the range, not just the latest:
read `git log <base>..HEAD` and group by theme (a 5-commit PR mentions all 5).
Issue precedence, same as `gh-pr:commit`: (1) explicit `/gh-pr:create <N>`, (2) recent
conversation `#N`, (3) range commit footers, (4) none → omit the link.

## Label derivation (Step 6)

Derive labels from conventional-commit types in `git log <base>..HEAD` and PR
scope; apply only labels that already exist (`GH_HOST="$TARGET_HOST" gh label
list --repo "$GH_REPO"`) — never create new ones. Mapping + safe-apply loop:
the "Label Mapping" and safe-apply sections above.
