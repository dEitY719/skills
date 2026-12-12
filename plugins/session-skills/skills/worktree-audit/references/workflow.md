# Audit workflow and safety gates

This is a procedure for an agent, not permission for unattended destructive
operations beyond the expressly bounded actions below. Paths may contain spaces:
use Git's NUL-delimited output and quote every path. Set `GIT_OPTIONAL_LOCKS=0`
for read-only git probes so index refreshes do not write the checkout. Resolve the argument with
`git -C "$path" rev-parse --show-toplevel` and use that root throughout.

## Preflight (before any write)

Record the absolute checkout root, `git worktree list --porcelain`, current
symbolic branch, HEAD, `git status --porcelain=v1 -z`, staged and unstaged
path sets, upstream, the selected remote URL, repository host/name, remote's
default base and existing PR for the branch and base. Resolve the main checkout
from `git worktree list --porcelain`, not from the supplied spelling of a path.
Use explicit host and repository on every `gh` query. A failed lookup is not a
negative answer. Confirm remote, host, repo, base, and PR identity before
writing or invoking other skills; if ambiguous, stop and explain. Do not
assume `origin` identifies the right destination when several remotes qualify.

A detached HEAD, unmerged entries, merge/rebase/cherry-pick/revert/bisect in
progress, staged changes or staged/unstaged overlap blocks writes. Preserve the
index intact; do not reset or stash. Check operation markers through
`git rev-parse --git-path`, including linked worktrees. `--audit-only` can
still report these conditions without changing state. Check the availability of
`gh-pr:commit` and `gh-pr:create` before any cleanup, branch creation or commit;
if unavailable, stop with the missing dependency and resume instructions.

## Evidence and classification

Run the collector and inspect enough evidence to identify content and its
source. HINTs, mtimes, names, and setup-document mentions are leads only. New
work and meaningful tracked modifications are commit candidates. Unknown intent,
unique data, secret-looking files, private material, and dangling links are
preserve/unknown: stop before commit, push or PR and report paths and reasons,
never their contents. Inspect tracked and untracked candidates for secrets;
never infer that a file is safe solely from its filename. Gitignore gaps are
proposals, not edits.

Automatically discard only untracked artifacts whose contents and actual
regeneration path have been verified. Recheck HEAD, index, and the exact path
identity and content immediately before each deletion; stop if anything changed.
A symlink must have a verified surviving target: remove only the link with
`rm -- "$path"` (no trailing slash, no recursive flag), and verify the target
still exists. A real directory may be removed with `rm -r -- "$path"` only
after `[ ! -L "$path" ]`, checking its contents and proving regeneration.
Do not recursively follow links. Never use `git clean`, `git reset --hard` or
bulk discard. `--audit-only` performs none of these actions.

Tracked revert needs either a specific user instruction for that path or proof
that the path is generated and HEAD is the appropriate restoration. Before
reverting, make an external per-path backup preserving bytes, mode, symlink and
index state; report its absolute location and exact restoration commands. If a
lossless backup or restoration cannot be proven, preserve the path and stop.
Revalidate HEAD, index and path snapshot immediately before the revert. Mixed
staged/unstaged entries always block. Do not use a broad checkout or restore.

## Commit and PR

Before branch changes or committing, fetch and inspect the selected base and
compare every commit in `remote/base...HEAD` and every candidate path to the
intended work. If any existing commit is unrelated or its ownership is unknown,
stop before push/PR and ask the user. A branch with no upstream may contain
unique commits: inspect it exactly the same way. A branch already pushed may
still have no PR: look it up and inspect its full range. If the checkout is on
a protected or default branch, create a feature branch only when switching
preserves every path and index entry and the branch name is not checked out in
another worktree; otherwise stop. Do not commit to a protected branch or bypass
hooks. Do not rewrite history or force push.

Before invoking `gh-pr:commit` or `gh-pr:create`, run the skill from the
resolved target checkout root: verify the active cwd with `git rev-parse
--show-toplevel` and stop if it differs. If the harness has no Skill tool,
read the installed skill's `SKILL.md` and follow it inline from that checkout;
never substitute raw commands for its gates. Return to the original cwd after.

Call `gh-pr:commit` for the explicitly approved related paths only; verify the
resulting commit and index. Since that skill stages relevant files itself,
stop if it cannot honor the path selection or if any staged entries exist.
Then re-read branch, HEAD, status, remote/base and full commit range. If there
is no diff and no unmerged commits, do not make an empty commit or PR. If a
matching existing open PR has the same repository, head and base, reuse it;
never make a duplicate. Otherwise invoke `gh-pr:create` after its checks pass.
Stop on missing skills, hooks, tests, credentials, permission or policy failure;
report the exact completed step and next action. Never bypass a gate.

After push or PR creation, re-query state. On retry, inspect existing commits,
upstream and PR before doing anything: reuse a pushed branch and existing PR,
and do not duplicate a commit after a PR creation failure. Treat `none-upstream`
as unknown remote state, not a clean or merged verdict.

## Removal and reporting

Default invocation and `--audit-only` never imply removal. Only when the user
explicitly asks to remove this linked checkout, all entries are resolved, the
checkout is clean, and the PR's actual merge is confirmed in the selected base,
call `session:worktree-teardown` from the main checkout; obey its preflight.
For an open or unverified PR, retain the worktree and report its URL. Never
remove the main checkout, call `git worktree remove` directly, or supply
`--force` unless the user explicitly requested it. Recheck state before handoff.

Report per-path evidence, verdict and action, with no sensitive content; the
branch, commit, PR URL, backup and restoration steps, teardown verdict, and
specific pending/failed next action. Failed lookups and external calls are not
successes. For audit-only report every proposed action without taking it.
