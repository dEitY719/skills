# session:worktree-audit — Help

## Synopsis

```
/session:worktree-audit [<checkout-path>] [--audit-only]
/session:worktree-audit [-h | --help | help]
```

The target defaults to the current checkout. The default invocation audits,
classifies and safely cleans verified artifacts, then attempts a commit and PR
for related work when the destination and full branch range are safe. It needs
`gh-pr:commit` and `gh-pr:create`; their checks and failure policies apply.
It never implies removal of the checkout.

`--audit-only` reports evidence, verdicts and proposed actions without changing
the checkout, index, remote, PRs or worktrees. Help does not inspect the repo.

Removal requires a separate explicit request, a linked worktree, clean state,
and a verified merge into base; an open PR or a push is not a merge. The
`session:worktree-teardown` preflight still applies, without implicit `--force`.

Uncertain, unique or sensitive work is preserved. Staging, conflicts, operations
in progress, unknown destination or unrelated branch history block writes. A
tracked revert needs path-specific authorization or proven regeneration, plus a
lossless external backup and restoration instructions. See `workflow.md`.

## Examples

```
/session:worktree-audit
/session:worktree-audit '../my app-worktree' --audit-only
/session:worktree-audit -h
```
