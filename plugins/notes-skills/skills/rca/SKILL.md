---
name: rca
description: >-
  장애·버그·반복 실수의 Root Cause Analysis 보고서 작성. Use for `/notes:rca`, "RCA 써줘",
  or "document this incident as a postmortem". Do NOT use for narrative 삽질 blog
  posts (notes:blog-dev-learnings) or daily work logs (notes:task-history).
disable-model-invocation: true
allowed-tools: Read, Glob, Grep, Write, Edit, Bash, AskUserQuestion
license: MIT
metadata:
  model_recommendation:
    tier: sonnet
    reason: "structured 9-section RCA generation with 4-audience policy branching, validation, and conditional commit"
    claude: prefer
    non_claude: advisory-only
---

# notes:rca

## Help

If args is `-h` / `--help` / `help`, read `references/help.md` verbatim and stop.

## Role & purpose

Auto-document incidents, bug fixes, and problem-solving conversations as
Jekyll-compatible, publication-ready markdown (YAML frontmatter + one `.md` file) at
`${RCA_REPO_PATH:-~/para/archive/rca-knowledge}/docs/analysis/YYYY-MM-DD-{slug}.md`,
using a fixed 9-section template carrying root cause analysis, prevention
checklists, and learning resources. One document serves four audiences: postmortem
review, technical blog, AI tool training, junior engineer onboarding.

## Trigger scenarios

Use for production incidents and postmortems, bug fixes with a non-obvious root
cause, "삽질" stories worth preserving, pattern-level failures spanning modules,
and anti-patterns found in code review.

## Options

See `references/options.md` for the full flag matrix (`--commit`,
`--audience <blog|private|internal>`, `--private`) and the `RCA_REPO_PATH`
environment variable that is the SSOT for the repository path.

## Workflow (stop on first failure)

Any Step that reports `[FAIL]` halts the chain — no retries, no partial
commits. Detailed instructions for each step live in
`references/phases-detail.md`.

1. **Step 1 — Gather**: interview / read source material; extract problem,
   root cause, solution, prevention. See `phases-detail.md` → Step 1.
2. **Step 2 — Draft**: apply the 9-section template from
   `references/document-template.md`; write to
   `${RCA_REPO_PATH}/docs/analysis/YYYY-MM-DD-{slug}.md`.
3. **Step 3 — Validate**: run `lib/validate-rca.sh <draft>` for the mechanical
   checks, then judge the rest yourself. See `phases-detail.md` → Step 3.
4. **Step 4 — Audience apply**: redact or enhance per `--audience`. See
   `references/audience-policies.md`.
5. **Step 5 — Commit (conditional)**: if `--commit`,
   `git -C "$RCA_REPO_PATH" add && commit`. Never pushes unless
   `RCA_AUTO_PUBLISH=true`. Requires the path to be a git working tree.
6. **Step 6 — Report**: read the verdict block in `## Output` with concrete
   next-action commands.

## Output

Success:

```
[OK] notes:rca — <slug>.md written
  path: ${RCA_REPO_PATH}/docs/analysis/<year>-<mm>-<dd>-<slug>.md
  words: <n>
  sections: 9/9
  audience: <all-four|blog|private|internal>

Next: cat ${RCA_REPO_PATH}/docs/analysis/<year>-<mm>-<dd>-<slug>.md
Then: git -C "${RCA_REPO_PATH}" push  (if --commit was used)
```

Failure:

```
[FAIL] notes:rca — Step <n>: <reason>
```

## SSOT — repository path

`$RCA_REPO_PATH` (default: `~/para/archive/rca-knowledge`) is the SSOT for every output path; set it once in your shell profile to override. Media is centralized in `${RCA_REPO_PATH}/_assets/`, never beside the document.

## Related skills

재사용 패턴 문서화는 [[notes:insight]], 작업 로그는 [[notes:task-history]], 서사형 삽질 블로그는 [[notes:blog-dev-learnings]].

## References

- `references/help.md` (verbatim usage) · `references/document-template.md` (9-section spec + frontmatter) · `references/phases-detail.md` (Step 1..6 detail).
- `references/options.md` (flag matrix + `RCA_REPO_PATH` env-var SSOT) · `references/audience-policies.md` (blog/private/internal redaction) · `references/examples.md` (small/medium/large sizing) · `lib/validate-rca.sh` (Step 3 mechanical checks; `--self-test`).
