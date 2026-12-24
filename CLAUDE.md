# skills

Development monorepo for the *-skills plugin repos. Issues and PRs go here.

## Layout

- `plugins/<repo>/` is byte-identical to the root of the `<repo>` mirror, apart from commits made on the mirror itself. Keep the root manifests there; do not add `.github/` inside it.
- CI lives only in the root `.github/`. Per-plugin check settings: `.github/plugins/<repo>.json` (a `run` key replaces the skill checks for a non-skill repo).

## Release

- After validation on `main`, `scripts/release.sh` publishes each mirror in the repo variable `MIRROR_ALLOWLIST`. Never force-push a mirror.
- Commits made on a mirror itself (for example, picture assets) are kept: the release pushes a merge of the split and the mirror's `main`. Do not copy them into `plugins/<repo>/`.
- A mirror edit to a file that comes from here is kept when it merges cleanly, with a warning in the release log. A merge conflict is never auto-resolved: it fails that mirror's release. Make `plugins/<repo>/` and the mirror agree on that file with a normal commit, then re-run.
- Versions are per plugin. When publishing would change `skills/`, `lib/`, `hooks/`, `commands/` or `agents/` on the mirror, the release patch-bumps that plugin; bump by hand only for minor or major.
- Never hardcode a git host or owner in scripts or workflows.
- No emojis. Do not commit secrets.
