# gh-issue:issue-review-all — Help

Every reviewer CLI reviews one OPEN GitHub issue in parallel and posts one
issue comment each. Nothing else is written.

## Usage

```
/gh-issue:issue-review-all <N|#N|issue-URL> [remote] [--ai L]
/gh-issue:issue-review-all -h | --help | help
```

## Arguments

| # | Name | Default | Description |
|---|------|---------|-------------|
| 1 | `<N>` / `#N` / issue URL | (required) | `N` and `#N` target the repo of `[remote]`. A URL (`https://<host>/<owner>/<repo>/issues/<N>`, `?query` and `#fragment` ignored) targets that host + repo. A `/pull/<N>` URL is refused (exit 2): use `/gh-verify:review-all`. |
| 2 | `[remote]` | `origin`; for a URL, the local remote naming that repo | Git remote that binds `GH_HOST` + `--repo`. With a URL it must name the URL's repo, else exit 2. A URL no local remote names is reviewed from a fresh `--depth 1` clone. |

## Flags

| Flag | Default | Description |
|------|---------|-------------|
| `--ai L` | by `~/.dotfiles-setup-mode` (skills#34): `external` claude,opencode,hermes; `internal` claude,claude-onprem,opencode,opencode-onprem,hermes,omp; `public` / missing / unreadable / unknown claude,codex,opencode,agy,hermes | Overrides the mode list. Reviewer CLIs to run: one name (`--ai codex`) or a comma list (`--ai codex,claude`, or `--ai=codex`). A name no mode lists, or a repeated one → exit 2. The issue text is untrusted input, and only codex, claude and claude-onprem run read-only (no Bash/Edit) with code access; hermes and omp get no file tools, and agy, opencode and opencode-onprem are only partly restricted. For an issue written by someone you do not trust, use `--ai codex,claude`. |
| `--force` | — | Refused (exit 2). The engine skips a lane this `gh` login already reviewed for the same material and has no bypass. To re-review, add a comment to the issue (the hash covers title, body and human comments) or delete the old review comment. |

## Env Vars

| Variable | Default | Description |
|----------|---------|-------------|
| `GH_ISSUE_REVIEW_TIMEOUT_SEC` | `540` | Per-lane cap in seconds. |
| `DOTFILES_ROOT` | `$HOME/dotfiles` | Where `shell-common` is looked up first; the vendored copy is used when it lacks the issue engine. |
| `LEAK_PATTERNS_ERE` | (dotfiles pre-push rules) | Internal PC + github.com only: a comment matching it, or an empty value, is held → `skip(leak-guard)`. |
| `DOTFILES_SETUP_MODE` | `~/.dotfiles-setup-mode` | `internal` / `external` / `public`; picks the default `--ai` list (`lib/review-lanes.sh`). For the leak guard an unreadable reader counts as internal; for the lane list it means the fallback five. |

## Exit codes

| Code | Meaning |
|------|---------|
| 0 | The fan-out ran. Lanes that failed are reported as `skip(<reason>)`, not as an error. |
| 1 | Pre-flight or runtime failure: not logged in, issue missing or not OPEN, tree could not be built. Nothing was posted. |
| 2 | Argument refused. |

## Examples

- `/gh-issue:issue-review-all 70` — this PC mode's lanes on `origin`'s issue #70.
- `/gh-issue:issue-review-all 70 --ai codex` — one lane.
- `/gh-issue:issue-review-all #12 upstream --ai codex,agy` — two lanes on `upstream`.
- `/gh-issue:issue-review-all https://ghes.example.com/team/svc/issues/3` — a GHES issue.
