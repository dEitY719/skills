# gh-setup-skills — Contributor Guidelines

This file is the AI context document for this repo. `AGENTS.md` is a symlink to
it, so Claude Code, Codex, Gemini CLI, and every other harness read the same
text. Edit `CLAUDE.md`; never replace the symlink with a second copy.

## What this repo is

A single-plugin skill marketplace. The plugin is named `gh-setup` and it bundles
six skills: five you run **once, when a repo is new** — not on every commit —
plus the read-only `env-audit`, which you run whenever you need to inspect a
repo's Actions configuration:

| Skill | Artifact it creates | Role |
|-------|---------------------|------|
| `label-bootstrap` | GitHub labels | Force-syncs the standard label SSOT (10 classification labels), renames the 3 alias labels in place, provisions every prefixed feed (pipeline-state, automation-exclusion, machine). |
| `kanban-bootstrap` | Projects v2 board | Creates the board, links the repo, replaces the Status options with the 6-column workflow, delegates its label step to `label-bootstrap`. |
| `docs-bootstrap` | `docs/` tree | Scaffolds the 8-leaf kind-split tree plus one policy `README.md`. Empty folders only. |
| `adr-bootstrap` | `docs/adr/` records | Writes the ADR rules README and template, numbers new ADRs (highest + 1), records supersession, audits with `--check`. |
| `add-ai-metrics` | Issue/PR bodies | Backfills the `tokens · human-h · ai-min` footer onto cards created before capture was automatic. |
| `env-audit` | Report + two `/tmp` files | Lists every Actions variable and secret the repo can see (org / repo / every environment), paginated to completion. Read-only. |

Three of the six write to a live GitHub repo that already has issues, PRs, and
labels attached to them. That is why every safety contract below is a hard rule
rather than a preference: a bad label prune or a rewritten issue body is not
something the user can undo from the CLI.

The skills were extracted from `dEitY719/dotfiles`
(`claude/skills/{gh-label-bootstrap,gh-kanban-bootstrap,gh-add-ai-metrics,devx-docs-bootstrap}`)
as a content snapshot at source commit
`b5f7fd1347e56c9a70e9b67ba15e7c5b7f1cf9ac` — no history rewriting. That
`claude/skills/` tree is a historical citation only: the dotfiles copies were
deleted in Phase 4-1 of that repo's migration plan (commit `ad0d33d5`,
dEitY719/dotfiles#1410 NF-1 / NF-3), so those paths no longer resolve. This is
Phase 2 of dEitY719/dotfiles#1410; `packaging-skills` was Phase 0 and
`harness-skills` was Phase 1 and owns the shared assets.

## Layout: root manifests, one flat `skills/`

This repo deliberately does **not** use the nested `plugins/<name>/skills/`
"mono" layout. Every harness manifest sits at the repo root and points at a
single flat `./skills/` directory:

```
.claude-plugin/{marketplace,plugin}.json   Claude Code
.codex-plugin/plugin.json                  Codex
.kimi-plugin/plugin.json                   Kimi CLI
.hermes-plugin/{plugin.yaml,__init__.py}   Hermes Agent
.opencode/plugins/gh-setup.js              OpenCode
.agents/plugins/marketplace.json           Antigravity
gemini-extension.json + GEMINI.md          Gemini CLI
skills/<name>/SKILL.md                     the skills themselves
```

Only Claude Code understands the nested mono layout. The other five harnesses
resolve manifests at the repo root and a skills tree at `./skills/`, so nesting
would silently cut this plugin down to Claude-Code-only. **Do not move the
manifests under a `plugins/` directory.**

## Shared assets live elsewhere — link, never copy

This repo owns none. Both belong to `dEitY719/harness-skills`:

**1. Per-harness tool mappings** (`references/*-tools.md` there, dEitY719/dotfiles#1410
F-5). Do not create a `references/` directory at this repo's root. If a doc here
needs a mapping, link to
`https://github.com/dEitY719/harness-skills/blob/main/references/<harness>-tools.md`.
One tool rename must stay one edit, not fifteen (NF-2). The single sanctioned
mirror is the condensed summary inside `.kimi-plugin/plugin.json`'s
`skillInstructions`, because Kimi CLI cannot read a reference file at load time;
keep it short and keep it pointing upstream.

**2. The reusable CI workflow** (`.github/workflows/skill-check.yml` there,
D-10). This repo's `validate.yml` calls it with `plugin-name: gh-setup` and one
`allow-emoji-paths` exemption. Do not fork it into a standalone workflow — a
check added upstream should apply here on the next run, which is the whole
point.

## Rules for changing skills

- **Skill directory name is the identity.** `skills/<name>/` must match the
  `name:` field in that skill's `SKILL.md` frontmatter, and that field is the
  **bare** name (`label-bootstrap`), never namespaced (`gh-setup:label-bootstrap`).
  CI fails on a `:` in the name. The harness supplies the `gh-setup:` prefix at
  invocation time.
- **The old `gh-` / `devx-` prefixes are gone and stay gone.** They stuttered
  against the namespace (`/gh-setup:gh-label-bootstrap`), so the migration
  dropped them (dEitY719/dotfiles#1410 F-4). Do not reintroduce them, and do not shorten the
  remaining names further — `label-bootstrap`, not `labels`.
- **Invocation form in prose is namespaced.** Body text referring to a skill as
  a command writes `/gh-setup:label-bootstrap`. The old dash-form aliases
  (`/gh-label-bootstrap`, `/devx-docs-bootstrap`) were dropped in the migration
  — do not reintroduce them.
- **Cross-repo references use the sibling repo's post-split namespace.** The
  `gh:` / `devx:` forms this repo used to cite are dead — those repos have since
  split, so `gh:issue-create` → `gh-issue:create`, `gh:issue-implement` →
  `gh-issue:implement`, `gh:pr` → `gh-pr:create`, `gh:pr-merge-train` →
  `gh-pr:merge-train`, `gh:pr-resolve-conflict` → `gh-resolve:conflict`,
  `gh:pr-resolve-ci-fail` → `gh-resolve:ci-fail`, `devx:pr-review-all` →
  `gh-verify:review-all`. Verify a name against that repo's
  `.claude-plugin/plugin.json` + `skills/<dir>/` before citing it; only the six
  siblings inside `skills/` take the `gh-setup:` prefix. The one exception is
  the `<!-- ai-metrics:gh-pr -->` / `<!-- ai-metrics:gh-add-ai-metrics -->`
  footer markers — those are an interop wire format shared with the skills
  that write cards in the first place, not invocation forms, and renaming one
  would break detection of every card already in the wild.
- **Progressive disclosure.** `SKILL.md` stays at or under 100 lines (CI
  enforces it — it fails on 101, not on 100) and names which `references/` file
  to read and when. Detail lives in `references/`; executable steps live in
  `lib/`. Do not inline either back into `SKILL.md` — `kanban-bootstrap` sits
  exactly on the limit and `add-ai-metrics` one line under, so any addition to
  those two needs a matching cut.
- **Description budget.** CI sums every skill description and fails past 5,440
  characters — Codex's context budget. The current total is about 1,370. Keep new
  descriptions tight anyway.
- **`lib/*.sh` is the contract, not a suggestion.** `label-bootstrap.sh`,
  `setup.sh`, `scaffold.sh`, `adr.sh`, and `env-audit.sh` hold the deterministic
  half of five of these skills. Wrap them, do not rewrite them: surface their `[OK]` / `[FAIL]` lines
  and their dry-run plans verbatim, and never swallow a warning to keep an exit
  code clean. CI shellchecks them at `--severity=warning`.

## Safety contracts

These are acceptance criteria carried over from dotfiles, not advice:

- **`label-bootstrap` never deletes without `--prune`.** Without that flag the
  prune step is skipped entirely — no listing, no deletes. With it, only labels
  outside (SSOT, every feed ∪ alias targets ∪ the GitHub default allowlist)
  go, and the set is computed **after** the renames so an alias source like
  `bug` is never a false positive. Alias renames use `PATCH new_name=`, never
  delete-then-recreate, so every issue already carrying the label keeps it.
  `--dry-run` makes zero mutating API calls. The label SSOT lives only in
  `skills/label-bootstrap/references/gh-labels.md`; never hardcode a second copy.
- **`kanban-bootstrap` targets `origin` only.** Never prompt for remote
  selection and never silently fall back to a different remote. Never echo a
  token, a collaborator list, or a project ID to stdout (NF-3). Ask once before
  hiding columns on what looks like a personal repo rather than inferring it
  from the collaborator count — that inference is the privacy leak the rule
  exists to prevent. Never run the smoke test without an explicit
  `--with-smoke-test`. Every `gh` call carries `GH_HOST`, because `--repo` alone
  names no server (dEitY719/dotfiles#1403 / dEitY719/dotfiles#1407).
- **`docs-bootstrap` defaults to `--dry-run`** and writes only on `--apply`. It
  scaffolds; it never migrates a populated `docs/`, never authors document
  bodies beyond `docs/README.md`, and never overwrites that README without
  `--force`.
- **`adr-bootstrap` defaults to dry-run** and writes only on `--apply`. It
  numbers ADRs as highest existing + 1, never by hand. `supersede` adds exactly
  one line to the old ADR's status section and touches nothing else there.
  It never authors ADR bodies, never overwrites `docs/adr/README.md` or
  `NNNN-template.md` without `--force`, and `--check` is read-only.
- **`add-ai-metrics` is a backfill and must stay idempotent.** A card already
  carrying an `<!-- ai-metrics -->` block is skipped, and bytes outside that
  block are never modified. Always pass `--repo`. `--force` recomputes the
  block, it does not blindly overwrite the body. Per-card failures are logged
  and the loop continues; `--limit` and `--budget` stop it early with a resume
  hint, since the run is idempotent.
- **`env-audit` is read-only.** Every `gh api` call is a `GET` and carries
  `--hostname`. Every list is paginated to an empty page and cross-checked
  against `total_count`; a failure on page 2 or later aborts the run with no
  partial report. An inaccessible tier is reported as `no access` /
  `not found`, never as an empty list. The report files are written under
  `umask 077` because the variables file holds values. Never replace the
  script with a one-shot `gh api` lookup — that is the silent first-page
  truncation the skill exists to prevent.

## Harness portability

These six are unusually portable: they are `gh` CLI calls, `lib/*.sh` scripts,
and file writes. None of them uses `WebFetch` or depends on `AskUserQuestion`.
`kanban-bootstrap` delegates its label step to `gh-setup:label-bootstrap` **by
skill name**, never by a `../` path (a single-skill install has no sibling
tree, dEitY719/gh-setup-skills#20); every harness maps "Invoke a skill" in
`harness-skills`' `references/*-tools.md`. The only harness-shaped gap is the two confirmation prompts
(`kanban-bootstrap`'s hide-columns question and `add-ai-metrics`'s
`Continue with N cards?`): harnesses without a structured question tool must ask
in the conversation and wait for a real reply. If you add a step that depends on
a Claude-Code-only capability, say so in `README.md`'s harness-support matrix and
open an issue against `harness-skills` so its `references/*-tools.md` gain the
fallback.

## Tests

`tests/run.sh` runs every `lib/*.sh --self-test` and `skills/*/tests/*.sh`
(called by the reusable `validate` workflow). `tests/bats/` holds bats suites
that exercise the shipped `lib/*.sh` functions directly (extracted by name in
`tests/bats/test_helper.bash`, never hand-copied); `.github/workflows/bats.yml`
runs them in CI. Locally:
`BATS_LIB_PATH=<path with bats-support,bats-assert> bats -r tests/bats`.

## Version bumps

The version appears in seven manifests: `.claude-plugin/marketplace.json`,
`.claude-plugin/plugin.json`, `.codex-plugin/plugin.json`,
`.kimi-plugin/plugin.json`, `.hermes-plugin/plugin.yaml`,
`gemini-extension.json`, and `package.json`. CI checks that they agree — bump
all of them together. Versioning is independent per repo (dEitY719/dotfiles#1410 D-9); this repo
does not move in lockstep with its siblings.

## No emojis

Anywhere in this repo, with exactly one exemption: `skills/add-ai-metrics/`.
That skill exists to write the ai-metrics footer, whose design intentionally
uses the chart / person / robot glyphs (dEitY719/dotfiles#317 F-2, PR dEitY719/dotfiles#320), and its
references quote the footer verbatim. `validate.yml` declares that subtree via
`allow-emoji-paths`; do not widen the exemption, and do not strip the glyphs
from the footer format to avoid it.
