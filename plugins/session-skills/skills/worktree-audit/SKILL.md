---
name: worktree-audit
description: >-
  Audit a checkout's leftover work, safely clean verified artifacts and carry
  related changes through commit and PR. Use /session:worktree-audit or
  --audit-only for a read-only report; removal requires an explicit request.
  Also use for "워크트리 삭제가 안 돼", "커밋해야 해?", or "cleanup worktree leftovers".
disable-model-invocation: true
license: MIT
allowed-tools: Bash, Read, Grep, Glob, Skill
metadata:
  model_recommendation:
    tier: sonnet
    reason: "judgment is the core — classify evidence and preserve uncertain work"
    claude: prefer
    non_claude: advisory-only
---

# session:worktree-audit — Audit and preserve work

## Help and arguments

`-h`, `--help`, or `help` prints `references/help.md` verbatim and stops.
Otherwise accept `[<checkout-path>] [--audit-only]` in either order, defaulting to the current
checkout. Reject extra or unknown arguments. The default invocation authorizes
safe cleanup and commit/PR of related work, but does not request worktree
removal or authorize arbitrary tracked reverts. `--audit-only` performs no
cleanup, checkout, stage, commit, push, PR, or teardown.

Read `references/workflow.md` before starting; it specifies the required
preflight, evidence, state checks, branch and PR safety gates, recovery and
report. `SKILL_DIR` is this skill's directory.

## 1. Discover and collect

Resolve the checkout root and identify main versus linked checkout, branch,
HEAD, index and working tree, operation in progress, upstream, target remote,
base and existing PR as specified in `references/workflow.md`. Block before
writes if ownership or state is ambiguous. Run:

```
bash "${SKILL_DIR}/lib/audit.sh" <checkout-root>
```

The collector is read-only; `references/audit-contract.md` defines its fields.
Use `references/artifact-patterns.md` as evidence, never as proof of ownership,
regeneration, or safe deletion.

Before any write, run `bash "${SKILL_DIR}/lib/preflight.sh" <checkout-root>`;
stop on `BLOCKED:`. The helper checks only local state; all other gates in
`references/workflow.md` still apply. For `--audit-only`, report its verdict
but continue the read-only audit.

Before each write, follow `references/decision-protocol.md`: supply freshly
observed evidence to `lib/decide.py`, obey its single action, and re-observe
afterward. It fails closed on incomplete evidence.

## 2. Judge and act

Classify each entry as commit, discard/revert, preserve/unknown or gitignore
gap, recording the reason without revealing sensitive contents. Follow the
per-path verification, snapshot, and backup rules in `references/workflow.md`.
`--audit-only` stops after this classification and report. Otherwise stop before
commit or push if any sensitive or uncertain item remains. Never edit
`.gitignore`; propose a follow-up issue instead.

## 3. Commit and PR

Inspect the full branch range and destination before any commit or push.
Invoke `gh-pr:commit` for only the approved paths and `gh-pr:create` for a
verified related range; reuse a matching existing PR. Follow their own gates;
missing dependencies, failures, unknown range or ambiguous destination stop
without bypass. A new branch is allowed only when the checkout changes can be
moved without loss and no other worktree holds it. Re-read actual state after
each step and reuse already completed work on retry. `none-upstream` is never
proof of a remote copy or merge.

## 4. Optional removal and report

Only a separate explicit request to remove the linked worktree permits
`session:worktree-teardown`, from the main checkout, after a clean tree and
confirmed merge into base. An open PR, push, or `none-upstream` is not a merge.
Never remove the main checkout or pass `--force` without explicit instruction.
Report each verdict and result, branch, commit, PR, backup and restoration
instructions, teardown status and next action. Distinguish success, pending and
failure; do not expose sensitive file contents.
