# Installing git for OpenCode

## Prerequisites

- [OpenCode.ai](https://opencode.ai) installed
- The `git sync` alias itself — this repo's skills orchestrate an existing
  `git sync` command; they do not install one. On the dotfiles setup it is the
  global git alias (`git/scripts/git-sync.sh`)
- `gh` CLI, authenticated against the host that owns the project's issue tracker
  (needed only for the Step 5 prevention issue)

## Installation

Add the plugin to the `plugin` array in your `opencode.json` (global or
project-level):

```json
{
  "plugin": ["git-skills@git+https://github.com/dEitY719/git-skills.git"]
}
```

OpenCode installs the package and runs `.opencode/plugins/git.js`, which appends
this repo's `skills/` directory to `config.skills.paths`. No symlinks and no
further config edits are needed — the native `skill` tool discovers
`sync-conflict` on the next session.

## Verify

```
skill sync-conflict
```

should load `skills/sync-conflict/SKILL.md`. If it does not, check that the
plugin entry resolved (OpenCode logs the plugin load) and that
`skills/sync-conflict/SKILL.md` exists in the installed copy.

## Notes

- The plugin injects **no** per-session bootstrap context. `sync-conflict` is
  situation-triggered (a stopped `git sync`); keep it out of the preamble.
- `sync-conflict` resolves conflicts on a local branch, not inside a GitHub PR
  rebase. PR conflicts belong to the `gh-resolve-skills` repo (`gh-resolve:conflict`).
- Per-harness tool mappings live in the sibling repo
  [`harness-skills/references/`](https://github.com/dEitY719/harness-skills/tree/main/references)
  (`opencode-tools.md`). This repo keeps no copy.
