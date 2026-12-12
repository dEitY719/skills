# git-skills — Contributor Guidelines

This file is the AI context document for this repo. `AGENTS.md` is a symlink to
it, so Claude Code, Codex, Gemini CLI, and every other harness read the same
text. Edit `CLAUDE.md`; never replace the symlink with a second copy.

## What this repo is

A single-plugin skill marketplace. The plugin is named `git` and bundles
git-level workflows that are **not GitHub PRs** — the gap between plain git
operations and the `gh-*` skill family:

| Skill | Role |
|-------|------|
| `sync-conflict` | Resolve an in-progress `git sync` merge conflict, finish the sync, review the root cause, file a prevention issue when the pattern will repeat. |

If a workflow needs the GitHub PR API (review, merge button, checks), it belongs
in a `gh-*` repo, not here. If it is pure local git plumbing with no workflow
around it, it does not need a skill.

## Design rules

- **Host-agnostic.** These skills run mostly on internal PCs but must never
  assume GHES. Any `gh` call resolves its host from `git remote -v` and pins
  `GH_HOST` (dEitY719/dotfiles#1403). The per-skill detail lives in
  `skills/sync-conflict/references/issue-filing.md`.
- **Preserve resolution work.** Never `git merge --abort` mid-flow; `git sync`
  resumes idempotently from `MERGE_HEAD`. Never auto-guess an ambiguous
  conflict — ask.
- **Generated artifacts are resolved by regeneration only**, never by editing
  conflict markers. Repo-specific regeneration commands live in
  `skills/sync-conflict/references/resolution.md`, not in SKILL.md.
- **Progressive disclosure.** SKILL.md stays under 100 lines; detail goes to
  `references/`. Trigger phrases (Korean + English) go in the frontmatter
  `description` (≤ 250 characters), not the body.
- **Standalone.** A skill may name another repo's SSOT document as *reading*
  (e.g. dotfiles `git/doc/README.md`), but must degrade gracefully when that
  document is absent — the procedure in `references/` must stand alone.

## SKILL.md conventions

- Frontmatter: `name`, `description` (pushy, bilingual triggers), `license: MIT`.
- Steps numbered, each step short; the "why" is one line, the "how" detail is in
  `references/`.
- Every run ends with the `[OK]`/`[FAIL]` report block defined in SKILL.md —
  keep that contract stable; downstream habits depend on it.
- New skills need `evals/evals.json` (prompts first, assertions later) and a row
  in the README table plus `docs/skill-guides/` + `docs/skill-output/` stubs.
- Version bump in `.claude-plugin/plugin.json` (and sibling manifests) before
  every push — the workspace copy symlinks into harnesses immediately.
