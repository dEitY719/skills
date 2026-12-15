# gh-flow-skills — Contributor Guidelines

This file is the AI context document for this repo. `AGENTS.md` is a symlink to
it, so Claude Code, Codex, Gemini CLI, and every other harness read the same
text. Edit `CLAUDE.md`; never replace the symlink with a second copy.

## What this repo is

A single-plugin skill marketplace. The plugin is named `gh-flow` and it owns one
axis of the GitHub workflow: **composition** — carrying a single issue all the
way to a reviewed PR in one run, by chaining the atomic skills that live in the
sibling repos of this family.

| Skill | Starts from | Role |
|-------|-------------|------|
| `issue` | An issue number | The ordinary chain: `gh-issue:implement` → `gh-pr:commit` → `gh-pr:create` → `gh-verify:review-all` → `gh-resolve:conflict` → `gh-resolve:outdated`, then a metrics report. Stops dead at the first failing step with a resume hint. |
| `autopilot` | An approved spec | One step earlier: writes the plan, files the issue, implements, opens the PR, answers review comments — with no approval checkpoints. Never merges. |
| `waves` | A set of issues with dependencies between them (default: every open issue) | Plans dependency waves, then per wave runs one worktree + one background worker per issue (`issue` → `gh-pr:merge`), and a serial `gh-verify:live` barrier before re-planning the next wave. |
| `wave` | One issue number | One issue through `issue` → `gh-pr:merge` → `gh-verify:merged` (fresh clone), then only its descendants (open issues marked `Spawned-from: #<parent>`), serially, via an internal queue loop capped by `--max-depth 3` / `--max-issues 10`. Each PR also gets a `visuals:eli5-comment` picture comment, committed into the PR and re-pinned to the merge commit (`skills/wave/references/eli5.md`; `--no-eli5` skips it). |

`waves` sits on top of `issue`. It starts from a set of issues whose order
matters — by default the whole open backlog: it runs independent ones in
parallel worktrees and verifies each wave live before the next — its reason
for existing is that a serial sweep cannot parallelize and a parallel run
without a barrier accumulates unverified merges. It absorbed the former
`drain` backlog sweep in #65 (`--track <T> --max-parallel 1 --max-waves 20
--no-merge [--author @me]` is the old serial default);
drain's every-item promotion was dropped for triage (#62, #64).
`wave` is `waves` narrowed to one issue and its descendant tree, run serially
and verified from a fresh clone (`gh-verify:merged`) instead of a running app:
its reason for existing is that `waves` re-queries every open issue in the repo,
so finishing one issue end to end drags unrelated ones in. Descendants are
recognised only by an explicit `Spawned-from: #<N>` body line, never by time.

**`waves` and `wave` need the whole plugin installed** (#47). They read
`gh-flow:issue`'s `references/` (`waves` also `gh-flow:wave`'s; `wave` also
`gh-flow:waves`'s) by name and
source `$CLAUDE_PLUGIN_ROOT/skills/issue/lib/target-binding.sh`, so a harness
that installs one skill directory alone (Hermes GitHub tap, `npx skills add`)
cannot run them. They stop at target binding with `gh-flow:<skill> stopped —
gh-flow plugin incomplete (<missing path>)` rather than guess. Do not vendor the
shared contracts into each skill to fix this: copies drift (#45). If a lone
install ever becomes a requirement, vendor only `lib/target-binding.sh` under
`lib/vendor/`, behind a drift guard proven red first.

**`wave` also needs the `visuals` plugin's `eli5-comment`** (dEitY719/skills#14),
the same way it needs the whole `gh-flow` plugin: a release whose
`publish_assets.sh` has `--in-repo` and whose `comment.py` has `--repin`. The
dependency is documented here and in the README only, not in a manifest; the
prerequisite check in `skills/wave/references/eli5.md` D5 detects the features
and stops with `gh-flow:wave stopped — eli5 prerequisites missing (<what>)`.
`--no-eli5` runs without it. `waves` does not use it: its `<ELI5_STEP>` fill is
`none`.

The remaining two split on how much of the lifecycle they own: `issue` starts
at an issue, `autopilot` at a spec. Merging them would erase exactly the
distinction that decides which one fits the input.

There is no skill for a push-blocked destination remote. The former relay pair
was deleted in #55: its first step fired a real `git push` as a capability
probe, and on a PC class where any push toward github.com is forbidden the
attempt itself is the violation; everywhere else it reduced to `issue`. Do not
reintroduce a push probe — a successor must decide its path from recorded
policy, with "never push" hard-coded as its first step.

**These are compositions, not implementations.** Each step delegates to the
atomic skill that owns it — `gh-issue:implement`, `gh-pr:commit`,
`gh-pr:create`, `gh-verify:review-all`, `gh-resolve:conflict`,
`gh-resolve:outdated`, `gh-issue:issue-create`. Do not reimplement an atom here. If a
step needs to change, it changes in the repo that owns it.

**None of them merges a PR.** `autopilot` stops at review on purpose; merging
stays a human decision. There are two explicit exceptions. The first is
`waves`, which merges by default and does not merge anything
itself either: each of its workers delegates to `gh-pr:merge`, whose approval
and protection gates still apply, and a refusal is reported `[FAIL] not merged`
with the PR left for a human — there is no raw `gh pr merge` fallback.
`waves --no-merge` merges nothing. The second is `wave`, under the same rule as
`waves`: its single worker per issue delegates to `gh-pr:merge` and nothing
else, a refusal is `[FAIL] not merged` (that issue's descendants are then not
processed), and `wave --no-merge` merges nothing. `gh-pr:merge-emergency` is
never called from this repo by any path.

The skills were extracted from `dEitY719/dotfiles`
(`claude/skills/{gh-issue-flow,devx-autopilot}`, plus two relay skills since
deleted in #55) as a content snapshot at source commit
`96c90bc8d961d51d9c3286dae730e8b928afdfc8` — no history rewriting. The dotfiles
originals are gone: `claude/skills/` was deleted there in Phase 4-1 of that
repo's migration plan (dEitY719/dotfiles#1410 NF-1 / NF-3, tracking issue
dEitY719/dotfiles#1678).

The `gh-issue-flow` / `devx-autopilot` prefixes were stripped on the way in. The
plugin name already supplies the namespace at invocation time, so
`/gh:issue-flow` became `/gh-flow:issue` and `/devx:autopilot` became
`/gh-flow:autopilot` (dEitY719/dotfiles#1410 §4, issue dEitY719/dotfiles#1678 F-2). Do not reintroduce the
prefixes or the old dash-form aliases.

## This repo's namespace is the only one the hooks accept

The two Stop hooks that keep `issue` and `autopilot` from ending a run early
live in `dEitY719/dotfiles`, not here:
`claude/hooks/gh_issue_flow_stop_guard.py` and
`claude/hooks/devx_autopilot_stop_guard.py`. Since that repo's Phase 4 they
match **only** this repo's markers — `gh-flow:issue` / `gh-flow-issue` and
`gh-flow-autopilot`. The pre-migration `gh:issue-flow` / `devx-autopilot` forms
appear in neither hook, `claude/skills/` has been deleted there, and its
automation (`shell-common/functions/gh_flow.sh`,
`shell-common/tools/custom/issue_watcher_cron.sh`) dispatches `/gh-flow:issue`
(dEitY719/dotfiles#1410 Phase 4, superseding D-12).

The consequence for this repo: **the terminal report strings and step markers in
`skills/issue/references/report-template.md` and `skills/autopilot/SKILL.md` are
a hook contract, not prose.** `gh-flow:issue complete (#<N>)`,
`gh-flow:issue stopped at step <i>/6`, `[step:gh-flow-autopilot/<id>] OK`,
`[OK] gh-flow:autopilot`, `[FAIL] gh-flow:autopilot` — changing any of them
without the matching hook change re-opens the early-stop regression those hooks
exist to prevent (dEitY719/dotfiles#333, dEitY719/dotfiles#383, and four later recurrences).

`waves`'s terminal strings — `gh-flow:waves complete` and `gh-flow:waves stopped —` in
`skills/waves/references/report-template.md` — are pinned under the same
contract, ahead of the guard that will match them, and its coordinator never invokes
`gh-flow:issue` itself, not even for `--help`, because the installed
`gh_issue_flow_stop_guard.py` counts that call as a chain start (#39). `wave`'s
are pinned the same way — `gh-flow:wave complete` and `gh-flow:wave stopped —`
in `skills/wave/references/report-template.md` — and its coordinator obeys the
same no-`gh-flow:issue` rule for the same reason.

## Layout: root manifests, one flat `skills/`

This repo deliberately does **not** use the nested `plugins/<name>/skills/`
"mono" layout. Every harness manifest sits at the repo root and points at a
single flat `./skills/` directory:

```
.claude-plugin/{marketplace,plugin}.json   Claude Code
.codex-plugin/plugin.json                  Codex
.kimi-plugin/plugin.json                   Kimi CLI
.hermes-plugin/{plugin.yaml,__init__.py}   Hermes Agent
.opencode/plugins/gh-flow.js               OpenCode
.agents/plugins/marketplace.json           Antigravity
gemini-extension.json + GEMINI.md          Gemini CLI
skills/<name>/SKILL.md                     the skills themselves
```

Only Claude Code understands the nested mono layout. The other five harnesses
resolve manifests at the repo root and a skills tree at `./skills/`, so nesting
would silently cut this plugin down to Claude-Code-only. **Do not move the
manifests under a `plugins/` directory.** CI fails if `plugins/` exists at all.

The OpenCode entry point's filename is load-bearing: it must be
`.opencode/plugins/<plugin-name>.js`, so `gh-flow.js`. `package.json`'s `main`
points at the same path.

## Shared assets live elsewhere — link, never copy

This repo owns none. Both belong to `dEitY719/harness-skills`:

**1. Per-harness tool mappings** (`references/*-tools.md` there, dEitY719/dotfiles#1410
F-5). Do not create a `references/` directory at this repo's root — the only
`references/` here are the per-skill ones under `skills/<name>/`. If a doc here
needs a mapping, link to
`https://github.com/dEitY719/harness-skills/blob/main/references/<harness>-tools.md`.
One tool rename must stay one edit, not fifteen (NF-2). The single sanctioned
mirror is the condensed summary inside `.kimi-plugin/plugin.json`'s
`skillInstructions`, because Kimi CLI cannot read a reference file at load time;
keep it short and keep it pointing upstream.

**2. The CI workflow** -- owned by the monorepo `dEitY719/skills`
(`.github/workflows/skill-check.yml`, settings in `.github/plugins/gh-flow-skills.json`). Do not
add checks inside this plugin directory.

## Rules for changing skills

- **Skill directory name is the identity.** `skills/<name>/` must match the
  `name:` field in that skill's `SKILL.md` frontmatter, and that field is the
  **bare** name (`issue`), never namespaced (`gh-flow:issue`). CI fails on a `:`
  in the name and on any mismatch with the directory. The harness supplies the
  `gh-flow:` prefix at invocation time.
- **Invocation form in prose is namespaced.** Body text referring to a skill in
  this repo as a command writes `/gh-flow:issue`.
- **Cross-repo references keep their own namespace.** `gh-issue:implement`,
  `gh-issue:issue-create`, `gh-pr:commit`, `gh-pr:create`, `gh-pr:reply`,
  `gh-pr:merge`, `gh-pr:merge-train`, `gh-verify:review-all`, `gh-verify:live`,
  `gh-verify:merged`,
  `gh-resolve:conflict`, `gh-resolve:outdated`, `gh-resolve:ci-fail`,
  `session:restart`, `session:schedule`, and `session:worktree-spawn` all live in other repos of this family, each under
  its own plugin's namespace. Write each exactly as its owning repo does; only
  siblings inside `skills/` take the `gh-flow:` prefix.
- **Progressive disclosure.** `SKILL.md` stays at or under 100 lines (CI
  enforces it) and names which `references/` file to read and when. Detail lives
  in `references/`. All four are within a line or two of the limit — when a step
  grows, move prose out; never delete a safety rule to buy lines.
- **Description budget.** CI sums every skill description and fails past 5,440
  characters — Codex's context budget — with a per-description cap of 1,024.
  Keep the "not this, that" disambiguation: `issue` takes an issue number and
  `autopilot` takes a spec, and that one sentence is what keeps them apart.
- **Honour each skill's safety contract.** These are acceptance criteria, not
  advice:
  - No skill here merges a PR by itself. `autopilot` stops at review by design.
    `waves` and `wave` workers delegate to `gh-pr:merge` and nothing else — no raw
    `gh pr merge`, no `gh-pr:merge-emergency`.
  - `waves`: the coordinator never calls `gh-flow:issue` (only workers do), one
    worker per worktree, merge judged by `mergeCommit.oid` only, live
    verification serial and only after every merge of the wave.
  - `wave`: the coordinator never calls `gh-flow:issue`, one worker per
    worktree, one issue at a time, merge judged by `mergeCommit.oid` only and
    re-checked by the coordinator, only `Spawned-from: #<N>`-marked descendants
    enter the queue (never another open issue), no recursive
    `Skill(gh-flow:wave)`, `--max-depth` / `--max-issues` overflow goes to
    `Next:`, a failed marker-issue creation stops the run, findings are
    triaged by `skills/wave/references/triage.md` (only a large real defect
    becomes a child issue — never every-item promotion), and the base is
    `git pull --ff-only`ed before each spawn (#62) — except in reuse mode,
    started inside the root issue's own worktree, which fetches instead and
    never pulls the main checkout (#71); every spawn passes `--no-enter`.
  - `issue` stops at the first failing step and prints a resume hint. It never
    retries a step and never skips one. The soft-fail exceptions
    (`gh-verify:review-all`, the merge-train wake, the metrics comment, the Step
    1.5 block comment) are enumerated in
    `skills/issue/references/constraints.md`; do not add another kind of
    exception without updating that file.
  - **Zero conversational text between the chained `Skill()` calls** of `issue`
    and `autopilot`, and `--no-next-hint` on `issue`'s first call. Both are
    mechanical guards against the early-stop failure mode, not style advice.
- **The shell-common loader is one shape, owned upstream.** Both sites —
  `autopilot`'s reference block and `skills/issue/lib/target-binding.sh` —
  use the canonical form from
  [`harness-skills` `references/plugin-root.md`](https://github.com/dEitY719/harness-skills/blob/main/references/plugin-root.md)
  verbatim: `unset -f` + `unalias`, `export SHELL_COMMON` **before** the `.`,
  the equality proof `[ "$(command -v <fn> 2>/dev/null)" = <fn> ]`, and
  `unset SHELL_COMMON` on the tier-5 arm. Do not adapt it locally — change it
  upstream and re-roll. `tests/plugin-root-loader.sh` is the guard; each of the
  three fixes is silent when reverted, which is why it exists (#25).
- **A skill addressing its OWN bundled scripts is the same convention, and a
  different carrier.** `$CLAUDE_PLUGIN_ROOT` is guarded before it is spliced
  into a path, and the file is then proved with `[ -f ]`; a default is never
  spliced in. `${CLAUDE_PLUGIN_ROOT:-.}` is the retired tier 4
  (harness-skills#22) and these skills run inside the repository under review,
  so that default sources a stranger's file. The #35/#36/#37 loader audit
  looked only at blocks loading a *vendored* helper and missed this carrier
  entirely (#27) — when you touch one, check the other.
- **Host pinning is not optional.** Every skill binds `TARGET_HOST` +
  `TARGET_REPO` from the remote URL before any `gh` call and prefixes each call
  with `GH_HOST=` (dEitY719/dotfiles#1403). Dropping the prefix sends a GHES repo's request to
  `github.com`, and `gh` reports no error when it lands on the wrong host — the
  divergence surfaces later as a "missing" issue or PR.

## Version bumps

The version appears in seven manifests: `.claude-plugin/marketplace.json`
(`plugins[0].version`), `.claude-plugin/plugin.json`, `.codex-plugin/plugin.json`,
`.kimi-plugin/plugin.json`, `.hermes-plugin/plugin.yaml`,
`gemini-extension.json`, and `package.json`. CI checks that they agree — bump
all of them together. Versioning is independent per repo (dEitY719/dotfiles#1410 D-9); this repo
does not move in lockstep with its siblings.

## No emojis

Anywhere in this repo. Token efficiency, and CI rejects them (it flags any
codepoint at or above `U+1F000`, plus `U+FE0F`). The dotfiles `ai-metrics`
footer exception (dEitY719/dotfiles#317 F-2) does **not** travel with the skills — the migrated
copies render that footer as plain text.
