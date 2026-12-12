---
name: scaffold-repo
description: >-
  Add a new skill plugin to the skills monorepo — manifests for every
  harness, flat skills/, copy-only import, CI config, empty mirror. Use
  for "새 플러그인 만들어", "스킬 묶어서 플러그인으로", "skills repo 신규 생성",
  "/packaging:scaffold-repo <name>". New plugins only.
disable-model-invocation: true
license: MIT
compatibility:
  tools: Read, Write, Edit, Bash, Glob
  network: required
metadata:
  model_recommendation:
    tier: sonnet
    reason: "multi-step composition: file writes + git/gh CLI orchestration; moderate complexity, no deep reasoning"
    claude: prefer
    non_claude: advisory-only
---

# Skills Plugin Creator (monorepo)

Add a `<domain>-skills` plugin to a monorepo checkout: `<mono>/plugins/<repo-name>/`
(the future mirror's root: split golden layout, root manifests, flat `skills/`,
**no `.github/`**, no `git init`) plus `<mono>/.github/plugins/<repo-name>.json`.
Skills are copied **without mutating the source**; the monorepo's release later
publishes the plugin to an empty public mirror `<owner>/<repo-name>`.
File list and CI gates: `references/options.md`.

## Help

If arg #1 is `-h`/`--help`/`help`, output `references/help.md` verbatim and
stop. No filesystem or network calls.

## Step 1: Parse & Validate

Flags, monorepo resolution, validation: `references/options.md`. Abort if `--src`
is missing, no monorepo is found, or `plugins/<repo-name>` or its
`.github/plugins/<repo-name>.json` exists; infer skills from chat, else ask.

## Step 2: Plan (always)

Print the `[PLAN]` block per `references/help.md`. `--dry-run` stops here.

## Step 3: Build the Plugin Tree + Mechanical Manifests

Run `skills/scaffold-repo/lib/scaffold_repo.sh --name <repo-name> --plugin <plugin> [--monorepo <mono>] --owner <owner> --host <host> --description "<one-line>" --plugin-description "<plugin desc>" --skill <skill> [--skill <skill> ...]` —
resolves the monorepo as Step 1 does, prints the plugin dir, writes every mechanical
file plus the CI config (`references/manifest-templates.md`). Aborts, no writes, on no
monorepo or an existing target.

## Step 4: Copy Skills (source is read-only) + Verify Frontmatter

`cp -r <src>/<skill> <mono>/plugins/<repo-name>/skills/` per skill — copy **into**
the parent `skills/` dir, never target `skills/<skill>` (nests to
`skills/<skill>/<skill>/`). Re-confirm each source dir unchanged afterward, then
run `references/options.md` -> "Copied-skill frontmatter" against the **copies**
(bare `name:` = dir, `description:`, `license: MIT`). Fix in the copy or abort —
never in `--src`.

## Step 5: Write the Prose Docs

Write `CLAUDE.md` (+ `AGENTS.md` symlink), `GEMINI.md`, `.opencode/INSTALL.md`,
`README.md` from `references/manifest-templates.md` + `references/readme-template.md`,
naming each copied skill (Step 4) with its real `description:` — Step 3's script
can't compose this.

## Step 6: Verify, then Commit on a Branch in the Monorepo

Run `packaging:structure-check <mono>/plugins/<repo-name> --single` (M1-M11 PASS).
Then `git -C <mono> switch -c feat/<repo-name>`, `git add plugins/<repo-name>
.github/plugins/<repo-name>.json`, `git commit -m "feat(<repo-name>): add plugin"`.
Never commit to `main`; open the PR the usual way.

## Step 7: Create the Empty Mirror Repo (outward-facing — confirm first)

After `GH_HOST=<host> gh auth status` and explicit confirmation: `gh repo create
<owner>/<repo-name> --public --description "<desc>"`. Push nothing to it — the
release publishes the first commit, unbumped.

## Step 8: Enable the Release (after merge — confirm first)

Once the branch is merged and pushed to the monorepo's `main`, read the
space-separated repo variable `MIRROR_ALLOWLIST` (`gh variable list -R <mono-repo>`),
and after confirmation set it to the old value plus ` <repo-name>` — never drop a
name. The next release on `main` publishes the mirror. **Never force-push.**

Then emit the `[OK]` report from `references/help.md`.

## Constraints

- **HARD-abort** on Step 1 validation, a Step 4 frontmatter violation, and a
  Step 7 `gh auth status` failure. Everything else fails loudly.
- **Source is copy-only** — never modify/delete/symlink `--src`. Not idempotent;
  `--dry-run` writes nothing. Confirm repo-create and the allowlist change;
  never force-push, never add `.github/` inside the plugin or a `claude-plugin-` name.

## Related Skills

`packaging:structure-check` (verify after scaffold-repo) · `packaging:structure-refactor` (fix an existing repo's layout) · `packaging:rename-repo` (rename to the team convention). This skill scaffolds.
