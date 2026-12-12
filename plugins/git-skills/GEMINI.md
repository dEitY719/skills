# git — skill index

One skill for git-level workflows that are not GitHub PRs. Each lives in this
extension's `skills/` directory and is task-triggered: load the one that matches
the job by reading its `SKILL.md`, then follow it.

| Skill | Read | Use when |
|-------|------|----------|
| `sync-conflict` | `@./skills/sync-conflict/SKILL.md` | A `git sync` stopped at a merge conflict and must be resolved, finished, reviewed for root cause, and — when the pattern will repeat — followed by a prevention issue. |

## Picking the boundary

- Merge conflict **inside a GitHub PR rebase** → a `gh-resolve` skill, not here.
- Anything needing the GitHub PR API (reviews, merge button, checks) → `gh-*`.
- A stopped `git sync` on a local branch → `sync-conflict`.

## Tool mapping for Gemini CLI

- "Run a shell command" -> `run_shell_command` (git status/add/sync and the
  regeneration commands are the whole job)
- "Read a file" -> `read_file`
- "Ask the user" -> `ask_user` (ambiguous conflicts must be asked, never guessed)
- "Create an issue" -> a `run_shell_command` running `gh issue create` with
  `GH_HOST` pinned from `git remote -v` — never a guessed host.

## Safety rules

- Never `git merge --abort` once resolution has started; `git sync` resumes
  idempotently from `MERGE_HEAD`.
- Never edit `<<<<<<<` markers in a generated artifact; regenerate it from its
  SSOT generator.
- Never guess which side of an ambiguous conflict survives — ask.
- Never file an issue on a guessed GitHub host.
