/packaging:scaffold-repo — Add a new skill plugin to the skills monorepo

Usage:
  /packaging:scaffold-repo <repo-name> [skill ...] --src <path> [--monorepo <path>]
                        [--host <ghes-host>] [--owner <owner>] [--plugin <name>] [--dry-run]
  /packaging:scaffold-repo help

Arguments:
  <repo-name>     Plugin/mirror repo name in `<domain>-skills` form (required).
                  A missing `-skills` suffix is auto-appended (you are told). A
                  `claude-plugin-` prefix is REJECTED — that is the pre-#1410
                  naming. Lowercase + hyphens only (GitHub repo naming rules).
  [skill ...]     Skill directory names to copy (space-separated). Omitted ->
                  inferred from the conversation; if not inferable, you are
                  asked for the list (never guessed).

Flags:
  --src <path>       Skill source directory.   REQUIRED — no default.
  --monorepo <path>  Monorepo checkout.        default: the enclosing git toplevel
                     if it is a monorepo, else ~/para/project/skills, else
                     ~/para/project/skills-monorepo (first that is a monorepo:
                     has .github/plugins/ and scripts/release.sh)
  --host <host>      GitHub host.              default github.com
  --owner <owner>    GitHub owner.             default dEitY719
  --plugin <name>    Plugin key (inner name).  default = <repo-name> minus the
                     `-skills` suffix  (harness-skills -> harness)
  --dry-run          Print the plan only — no files, no commit, no repo.
  -h | --help        Print this help and stop. No filesystem or network calls.

Plan output (Step 2, always printed):
  [PLAN] packaging:scaffold-repo
    Repo name   : harness-skills
    Plugin key  : harness
    Monorepo    : ~/para/project/skills
    Plugin dir  : plugins/harness-skills/
    CI config   : .github/plugins/harness-skills.json
    Skills to copy (N):
      <src>/<skill>                     -> skills/<skill>
      ...
    Mirror repo : github.com/dEitY719/harness-skills (created empty)
    Dry-run     : off
  (--dry-run stops here.)

Behavior (split golden layout — 1 repo = 1 plugin, dotfiles#1410 P-1):
  1. Parse & validate (naming, --src exists, monorepo found, plugin dir and
     CI config not present, skill list).
  2. Print the plan (stop if --dry-run).
  3. Run lib/scaffold_repo.sh: plugins/<repo-name>/ with root manifests for
     all seven harnesses (.claude-plugin/, .codex-plugin/, .kimi-plugin/,
     .hermes-plugin/, .opencode/, .agents/, gemini-extension.json), flat
     skills/, docs/skill-guides/, docs/skill-output/, package.json, LICENSE,
     .gitignore — no .github/, no git init — plus the monorepo CI config
     .github/plugins/<repo-name>.json.
  4. Copy each skill into skills/ (cp -r). Source is RE-VERIFIED unchanged,
     then each COPY's frontmatter is checked (bare name = directory,
     description, license: MIT, <= 100 lines). Violations are fixed in the
     copy or abort -- never in --src.
  5. Write the prose docs: CLAUDE.md (+ AGENTS.md symlink), GEMINI.md,
     .opencode/INSTALL.md, README.md, naming each copied skill from its real
     description.
  6. packaging:structure-check --single -> M1-M11 PASS, then commit on a new
     branch in the monorepo (never main); open the PR the usual way.
  7. gh repo create <owner>/<repo-name>, empty (after gh auth status + user
     confirmation). Nothing is pushed to it.
  8. After the PR is merged to main: append <repo-name> to the repo variable
     MIRROR_ALLOWLIST (after confirmation). The next release publishes it.

Completion report:
  [OK] packaging:scaffold-repo
    Plugin : <mono>/plugins/<repo-name>/  (branch feat/<repo-name>)
    Mirror : https://<host>/<owner>/<repo-name>  (empty until the release)
    Skills : N copied
    Check  : M1-M11 PASS
    Next   : merge the PR, then add <repo-name> to MIRROR_ALLOWLIST
             docs/skill-guides/ 시각 가이드 추가 -> /visuals:visualize

Safety:
  - --src is REQUIRED and has no default: a missing --src is a Step 1 HARD
    abort with an error, never a prompt and never a guessed path.
  - Source (--src) is COPY-ONLY — never modified, moved, deleted, symlinked.
    A frontmatter violation is fixed in the copy, never at source.
  - No monorepo found, or plugins/<repo-name> or its CI config already
    exists -> ABORT, nothing written (not idempotent).
  - Mirror repo creation and the MIRROR_ALLOWLIST change are outward-facing —
    confirmed before each. gh auth status is checked before any gh call.
  - Never push to the mirror and never force-push; the release publishes it.

Examples:
  /packaging:scaffold-repo harness-skills ai-context --src <skills-dir>
  /packaging:scaffold-repo harness ai-context --src <skills-dir> --dry-run
  /packaging:scaffold-repo visuals-skills visualize --src <skills-dir> --monorepo <mono>
  /packaging:scaffold-repo help

Sister skills:
  /packaging:structure-check     — read-only audit (run after scaffold-repo)
  /packaging:structure-refactor  — fix an existing repo's structure
  /packaging:rename-repo         — rename a repo to the team convention
