# Deterministic decision protocol

Run `lib/decide.py` with a fresh JSON observation on stdin before every write
and again after every action. It prints one JSON action; exit 1 / `stop` means
stop. It performs no write and does not collect evidence: the agent must carry
out `workflow.md`'s checks, provide true observations, and never substitute
assumptions for failed queries. No persistent workflow file is required.

Provide booleans `audit_only`, `local_ok` (the preflight succeeded), `target_ok`
(remote, base and PR lookup succeeded unambiguously), `dependencies_ok`,
`scope_ok` (all branch commits related), `snapshot_current` (HEAD, index and
relevant paths were checked again), `sensitive`, `uncertain`,
`protected_branch`, `switch_safe`, `unmerged_commits`, `needs_push`,
`remove_requested`, `linked_worktree`, `merge_in_base`, `checkout_clean`;
`commit_paths` is a JSON array of explicitly approved paths; `cleanup` is a JSON
array of items; `pr_state` is `none`, `open`, `merged`, or `closed`. Supply all
fields even where an earlier condition would stop. For audit-only only
`audit_only` is needed. Treat failures and unsupported observations as false or
unknown, never as successful facts.

Each cleanup item has `path`, `kind` (`untracked-file`, `untracked-dir`,
`symlink`, `tracked-revert`), `verified` (contents and regeneration verified)
and `unchanged` (immediate revalidation). A directory also requires
`not_symlink`; a symlink requires `target_exists`; a tracked revert requires
`revert_authorized` and `backup_verified`. Paths are exact checkout-relative
paths, with no trailing slash. An agent must validate containment without traversing intermediate symlinks and follow all
rules in `workflow.md` before setting any of these booleans.

Map actions to actual operations: `discard` / `revert` one path as prescribed
by `workflow.md`; `create_branch` safely switch to an unused feature branch;
`commit` invoke `gh-pr:commit` with the exact approved paths; `create_pr` invoke
`gh-pr:create`; `push` push only the inspected branch without force to its
verified remote (for an already-open matching PR); `teardown` invoke
`session:worktree-teardown` from main; `report` stop successfully; `stop` stop
with the reason. A missing skill or failed command stops immediately; never
feed a simulated success back into the next observation. Confirm the actual
HEAD, index, paths, branch, remote and PR after every action. In particular,
a failed create after a successful push is retried by observing the existing
branch and PR state, not by committing again. `needs_push` is based on a
verified remote comparison; no upstream alone means unknown, not false. For a
new branch, query the exact remote branch explicitly: a successful lookup
proving it absent sets `needs_push=true`; a lookup error is unknown and blocks.
Set `unmerged_commits=true` only after comparing the full branch against the
verified base. The selected target and exact branch must match the PR lookup.

## Example observation

After verifying a new feature branch with one related commit, a confirmed
absent remote branch, no existing PR, and a clean index, a valid input is:

```json
{"audit_only":false,"local_ok":true,"target_ok":true,"dependencies_ok":true,
 "scope_ok":true,"snapshot_current":true,"sensitive":false,"uncertain":false,
 "protected_branch":false,"switch_safe":true,"unmerged_commits":true,
 "needs_push":true,"remove_requested":false,"linked_worktree":true,
 "merge_in_base":false,"checkout_clean":true,"commit_paths":[],
 "cleanup":[],"pr_state":"none"}
```

The action is `create_pr`. `local_ok` comes only from the preflight;
`target_ok` from successful pinned remote/base/PR queries; `scope_ok` from
inspecting the complete base-to-HEAD range; `snapshot_current` from the
immediate HEAD/index/path recheck. Classification and secret evidence must be
independently inspected; no file name or mtime alone supplies those booleans.
