# skills

Development monorepo for the *-skills plugins. Each `plugins/<repo>/` is published to its own distribution repo (a read-only mirror); install plugins from there.

## Install

### Claude Code: one marketplace for every plugin

This repo's root `.claude-plugin/marketplace.json` (marketplace `skills`) lists every plugin and fetches each one from its mirror.

```sh
claude plugin marketplace add dEitY719/skills
claude plugin install <plugin>@skills
```

In a session, `/plugin marketplace add dEitY719/skills` and `/plugin install <plugin>@skills` do the same.

### Other harnesses: per mirror

Replace `<repo>` with the mirror from the table below. These commands are copied from the mirror READMEs; the exceptions are in the Notes column.

| Harness | Command |
| :- | :- |
| Claude Code (single mirror) | `/plugin marketplace add dEitY719/<repo>` then `/plugin install <plugin>@<repo>` |
| Codex | `codex plugin install dEitY719/<repo>` |
| Kimi CLI | `kimi plugin install dEitY719/<repo>` |
| Hermes Agent | `hermes plugins install dEitY719/<repo>` |
| OpenCode | Follow `.opencode/INSTALL.md` in the mirror (a `plugin` line in `opencode.json`) |
| Gemini CLI / Antigravity | `gemini extensions install https://github.com/dEitY719/<repo>` (Antigravity shares `~/.gemini`) |
| npx skills | `npx skills add dEitY719/<repo>` |

## Plugins

| Plugin | Mirror | Notes |
| :- | :- | :- |
| `authoring` | [authoring-skills](https://github.com/dEitY719/authoring-skills) |  |
| `skills-map` | [claudecode-mods](https://github.com/dEitY719/claudecode-mods) | Claude Code only (a Claude Code mod). |
| `cache-watch` | [claudecode-mods](https://github.com/dEitY719/claudecode-mods) | Claude Code only (a Claude Code mod). |
| `claudecode` | [claudecode-skills](https://github.com/dEitY719/claudecode-skills) |  |
| `devenv` | [devenv-skills](https://github.com/dEitY719/devenv-skills) |  |
| `gh-flow` | [gh-flow-skills](https://github.com/dEitY719/gh-flow-skills) | No npx skills: its skills read each other's files, so install the whole plugin. |
| `gh-issue` | [gh-issue-skills](https://github.com/dEitY719/gh-issue-skills) |  |
| `gh-pr` | [gh-pr-skills](https://github.com/dEitY719/gh-pr-skills) |  |
| `gh-resolve` | [gh-resolve-skills](https://github.com/dEitY719/gh-resolve-skills) |  |
| `gh-setup` | [gh-setup-skills](https://github.com/dEitY719/gh-setup-skills) |  |
| `gh-verify` | [gh-verify-skills](https://github.com/dEitY719/gh-verify-skills) |  |
| `git` | [git-skills](https://github.com/dEitY719/git-skills) | Its README documents only Claude Code and npx skills. |
| `harness` | [harness-skills](https://github.com/dEitY719/harness-skills) |  |
| `herdr` | [herdr-skills](https://github.com/dEitY719/herdr-skills) | Its README documents only Claude Code and npx skills. |
| `notes` | [notes-skills](https://github.com/dEitY719/notes-skills) |  |
| `packaging` | [packaging-skills](https://github.com/dEitY719/packaging-skills) |  |
| `pkm` | [pkm-skills](https://github.com/dEitY719/pkm-skills) |  |
| `session` | [session-skills](https://github.com/dEitY719/session-skills) |  |
| `spec-flow` | [spec-flow-skills](https://github.com/dEitY719/spec-flow-skills) |  |
| `video` | [video-skills](https://github.com/dEitY719/video-skills) | Needs the official hyperframes plugin first (see its README). |
| `visuals` | [visuals-skills](https://github.com/dEitY719/visuals-skills) | npx skills takes the URL form: `npx skills add https://github.com/dEitY719/visuals-skills`. |

`design-skills` and `financial-skills` are not plugins: they install pinned third-party skills with `make install` (see their READMEs).

`tests/marketplace-list.sh` fails when this list drifts from `plugins/`.
