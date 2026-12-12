# skills

Development monorepo for the *-skills plugin repos. Issues and PRs go here.

## Layout

- `plugins/<repo>/` is byte-identical to the root of the `<repo>` mirror. Keep the root manifests there; do not add `.github/` inside it.
- CI lives only in the root `.github/`. Per-plugin check settings: `.github/plugins/<repo>.json`.

## Release

- `split-push.yml` pushes changed history to each mirror in the repo variable `MIRROR_ALLOWLIST`. Never force-push a mirror.
- A non-fast-forward failure means someone committed to the mirror: bring that commit into `plugins/<repo>/` here, then re-run.
- Bump the plugin version in every manifest when shipped content changes. Claude Code does not update on an unchanged version.
- Never hardcode a git host or owner in scripts or workflows.
- No emojis. Do not commit secrets.
