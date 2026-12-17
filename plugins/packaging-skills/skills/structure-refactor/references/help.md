/packaging:structure-refactor — Fix a claude-plugin marketplace repo's structure

Usage:
  /packaging:structure-refactor [repo-path] [--apply] [--mp|--op] [--single|--mono]
  /packaging:structure-refactor help

Arguments:
  [repo-path]   Path to the claude-plugin repo to fix (optional).
                Defaults to the current directory.

Flags:

| Option | Description | Default |
|--------|-------------|---------|
| `[repo-path]` | repo to fix | current directory |
| `--apply` | execute the plan | off (dry-run) |
| `--mandatory` / `--mp` | scope M1-M10 only | on |
| `--recommended` / `--op` | scope M1-M10 + R1-R5 (R1 guides via `/visuals:visualize`, R2 stubs, R4 naming correction, R5 README link backfill; R6-R8, R10-R14 stay audit-only WARNs) | off |
| `--single` | force the SINGLE target layout (repo itself is one plugin; marketplace source `"./"`, skills at root `skills/<s>/` — no `plugins/` dir created) | off (auto-detect) |
| `--mono` | force the MONO target layout (repo bundles many plugins; source `"./plugins/<name>"`, skills at `plugins/<p>/skills/<s>/`) | off (auto-detect) |
| `-h` / `--help` | print help and stop | — |

M11 (skills at repo-root `skills/`; any mono layout FAILs it in
/packaging:structure-check) is auto-fixed only for a mono repo with exactly
one plugin root: refactor converts it to single (see below).

`--single` / `--mono` override auto-detection (last one wins) and name the
**target** mode — see "Layout conversion is NOT supported" below when it
differs from the detected current one. `--mp` and `--op` together → error.

Layout modes & auto-detection:
  Without a flag the CURRENT layout is detected (same priority as
  /packaging:structure-check):
    1. --single / --mono flag (forces the TARGET mode)
    2. marketplace.json plugins[].source  ("./" => single, "./plugins/.." => mono)
    3. filesystem fallback  (plugins/*/ => mono ; root plugin.json => single)
    4. still ambiguous => defaults to mono, header marks "(추정)"
  Refactor fixes toward the detected mode's golden layout and prints the
  mode in the plan/report header.

Layout conversion — mono (1 plugin) -> single only:
  A detected mono repo with exactly one plugin root targets single (M11).
  The plan lists "[M11]" lines: git mv plugins/<p>/skills/* -> skills/,
  plugin.json -> .claude-plugin/, the R12 harness manifests (gemini, codex,
  hermes; manifest dirs whole, GEMINI.md along with gemini-extension.json)
  plus .kimi-plugin/, .opencode/, .agents/, package.json, AGENTS.md
  -> repo root, plugins/<p>/scripts/* -> scripts/, rewrite
  marketplace.json (source "./", pluginRoot removed), rmdir the empty
  plugins/, fix plugins/<p>/ path references in moved files, README, docs/, .github/.
  README, docs/, CLAUDE.md, LICENSE, tests/ stay, with a warning; so does a
  Kimi/OpenCode/Agents/package.json/AGENTS.md item the root already has, or
  a package.json/AGENTS.md symlink (its target does not move).
  --apply performs it (never over an existing destination); re-run
  afterwards for the remaining fixes. Already single -> no-op. --mono keeps
  the repo mono (M11 stays FAIL).
  Any other conversion (single -> mono, mono with 2+ plugins) is NOT
  performed: the plan shows a "[convert] ... 현재 미지원" line and --apply
  stops without writing. This guard stops refactor from force-restructuring
  a valid single repo (e.g. Superpowers) into mono.

Behavior:

  DRY-RUN (default)    Compute current → target diff and print the ordered
                       plan. No file is created, moved, or edited.
  --apply              Run the plan:
                         - create missing dirs (.claude-plugin/,
                           docs/skill-guides/, docs/skill-output/,
                           plugins/<p>/skills/)
                         - move misplaced files with `git mv` (history-safe;
                           falls back to `mv` outside a git repo)
                         - write minimal marketplace.json / plugin.json
                           skeletons from discovered plugin/skill names
                         - inject a missing plugins[].source into an existing
                           marketplace (M7, dEitY719/dotfiles#1084 install-fail
                           fix): git URL from homepage/repository, else the
                           mode's local path
                         - prune unknown top-level plugin.json fields (M10,
                           dEitY719/dotfiles#1084 load-fail fix): e.g. a
                           schema-violating skills array; a .bak backup is kept
                         - (--op only) generate R1 per-skill guides by
                           delegating to /visuals:visualize (real content;
                           skipped when the file already exists), create R2 usage
                           placeholder stubs, correct R4 naming mismatches,
                           backfill missing R5 README guide+usage links, and
                           auto-activate GitHub Pages (github.com + GHE)

R1 vs R2 boundary (--op):
  R1 guides are real content — delegated to /visuals:visualize and written to
  docs/skill-guides/<skill>.html; idempotent (skipped when it already exists),
  and it falls back to a TODO stub when /visuals:visualize is unavailable.
  R2 usage samples stay placeholder stubs: an empty file with a TODO header
  pointing at /visuals:visualize for a later pass. /visuals:excalidraw-diagram is
  never called by this skill.

Safety:
  - GitHub Pages activation and R5 link backfill are soft-fail: a missing token
    scope or unreachable host warns and continues — it never aborts the run.
  - Not a git repo → warning (moves use plain `mv`).
  - Dirty tree → shows dry-run plan; requires explicit --apply to write.
  - Idempotent: an already-standard repo (within scope) is a no-op.

Examples:
  /packaging:structure-refactor                  # dry-run, mandatory scope
  /packaging:structure-refactor --apply          # apply mandatory (= --mp)
  /packaging:structure-refactor --apply --op     # apply mandatory + recommended
  /packaging:structure-refactor --op             # dry-run, recommended scope
  /packaging:structure-refactor ../superpowers --single  # fix toward single layout
  /packaging:structure-refactor . --mono --apply # fix toward mono layout
  /packaging:structure-refactor ../repo --apply
  /packaging:structure-refactor help

Sister skill:
  /packaging:structure-check   — read-only audit (run first, and again
                                      after --apply to verify)
