---
name: discussion-create
description: >-
  Save the current chat as an RFC-shaped GitHub Discussion (default `Ideas`).
  Use for /gh-issue:discussion-create, "이 대화 RFC 로 등록",
  "깃허브 디스커션으로 남겨". Refuses a decided to-do — that is gh-issue:issue-create.
  Options: references/options.md.
disable-model-invocation: true
license: MIT
allowed-tools: Bash, Read, Grep
compatibility:
  network: required
metadata:
  model_recommendation:
    tier: sonnet
    reason: "chat→RFC summarization with category classification + refusal-capable routing guard"
    claude: prefer
    non_claude: advisory-only
---

# gh-issue:discussion-create — Conversation -> Ideas Discussion

## Help

If arg #1 is `-h`, `--help`, or `help`, read `references/help.md` and
output its content verbatim, then stop. No API calls.

**Stop-on-error policy** — HARD (`[FAIL]`, stop): Step 1 repo/host resolution, Step 2.1 routing guard, Step 4 GraphQL (non-zero exit). SOFT (`[WARN]`, continue): Step 3.5 metrics + footer append.

## Role

Convert the chat into a GitHub Discussion (default `Ideas`/RFC) — an
Open-Questions-forward body posted via the `createDiscussion` GraphQL mutation —
executing once the routing guard passes and printing only the URL. Categories
`Ideas` / `Q&A` / `Announcements` / `Lessons` →
[`references/category-table.md`](references/category-table.md).

## Options

Arguments (positional `[remote]`/`[category]`, `--force-discussion`, `GH_DISABLE_AI_METRICS`,
`-h`/`--help`/`help`) → [`references/options.md`](references/options.md).

## Step 1: Detect Repo Context

Record `START_TS=$(date +%s)` for Step 4. Parse args, confirm a git repo, then bind
`TARGET_REPO` **and** `TARGET_HOST` from that one remote URL and `export GH_HOST="$TARGET_HOST"` — substeps in
[`references/repo-resolution.md`](references/repo-resolution.md). Step 4's `gh api graphql` calls take no `--repo`, so that exported `GH_HOST` is their only host selector (dEitY719/dotfiles#1403). No silent `origin` fallback on a missing remote.

## Step 2: Classify the Conversation

Pick exactly one category (default `Ideas`) per
[`references/category-table.md`](references/category-table.md) (mirrors the
discussions-policy SSOT). An explicit `[category]` still runs the Step 2.1
guard — body shape changes, not the check.

## Step 2.1: Routing Guard (Issue-vs-Discussion)

Per the SSOT routing tree (principle #1 "Issue is default"), apply the trigger
signals in [`references/scope-guard.md`](references/scope-guard.md): a **decided
to-do** -> stop with that file's "Refusal format" (destination `/gh-issue:issue-create`;
override with `--force-discussion`); ambiguous-noun-list / ≥3-component-mix ->
emit the same 1~2 line clarification as `gh-issue:issue-create` and wait. Load-bearing
requirement F-3 + F-4 (issue dEitY719/dotfiles#617) — never disable without a SSOT update.

## Step 3: Draft the Discussion Body

Use the body skeleton in [`references/rfc-template.md`](references/rfc-template.md), in the
conversation language. **Do NOT over-compress** — preserve file paths,
outputs, decisions, trade-offs, and the discussion log (a 200-line RFC is
fine). For non-`Ideas` categories, swap per that file's "Category variants".

## Step 3.5: Compute AI Metrics

Read `references/metrics-baseline.md` of the `gh-issue:issue-create` skill (shared
contract) and bind `TOKENS`, `HUMAN_H`, `ELAPSED` for Step 4 (inputs: `START_TS`,
category, title + body; for `Ideas`, size like `feat`).

## Step 4: Create the Discussion

Write the body to a `mktemp` file `$BODY`, append the ai-metrics footer, then run
`URL=$(bash "$PLUGIN_ROOT/lib/create-discussion.sh" "${TARGET_REPO%%/*}" "${TARGET_REPO##*/}" "$CATEGORY" "$TITLE" "$BODY")`
— footer call, exit codes and the three GraphQL calls: [`references/create-cmd.md`](references/create-cmd.md). 확인 질문하지 말고 즉시 실행.

## Step 5: Report

Print the `[OK]` / `[FAIL]` block + `Next:` hint per
[`references/report-template.md`](references/report-template.md). A
routing-guard refusal (Step 2.1) prints its own message and skips Steps 3-5.

## Constraints

Operating invariants (always `--repo`, fail on missing remote, guard active
for all categories, no log over-compression, `--force-discussion`
bypass-only, no confirmation prompt, no category-ID cache) live in
[`references/constraints.md`](references/constraints.md).

## Related Skills

`gh-issue:issue-create` — same capture, different lifecycle: a decided to-do belongs
there (it can also route in here via `--as-discussion <category>`).
