/packaging:structure-check — Audit a claude-plugin marketplace repo's structure

Usage:
  /packaging:structure-check [repo-path] [--single | --mono]
  /packaging:structure-check help

| Option | Description | Default |
|--------|-------------|---------|
| `[repo-path]` | repo to audit | current directory |
| `--single` | force the single layout (repo itself is one plugin; marketplace source `"./"`, skills at root `skills/<s>/`) | off (auto-detect) |
| `--mono` | force the mono layout (repo bundles many plugins; source `"./plugins/<name>"`, skills at `plugins/<p>/skills/<s>/`) | off (auto-detect) |
| `-h`/`--help`/`help` | print this help and stop | — |

`--single`/`--mono` are mutually exclusive; if both are given, the last one
wins.

Layout modes & auto-detection:
  Without a flag the mode is detected in priority order:
    1. --single / --mono flag (if given)
    2. marketplace.json plugins[].source  ("./" => single, "./plugins/.." => mono)
    3. filesystem fallback  (plugins/*/ => mono ; root plugin.json => single)
    4. still ambiguous => defaults to mono, header marks "(추정)"
  The detected mode is printed in the report header.

What it checks (read-only — never edits; paths shown for mono | single):

  Mandatory (M1-M11 — missing → FAIL)
    M1  .claude-plugin/marketplace.json        exists + valid JSON
    M2  >=1 plugin root                         plugins/<p>/ | root plugin.json
    M3  plugin.json valid                       plugins/<p>/.claude-plugin/ | root .claude-plugin/
    M4  SKILL.md valid                          plugins/<p>/skills/<s>/ | skills/<s>/
    M5  docs/skill-guides/ + docs/skill-output/ both directories exist
    M6  README.md                              exists
    M7  plugins[].source present                each element carries one (claude-plugin-jira#61)
    M8  plugins[].source shape valid            local path | { source:url, url:… }
    M9  mono plugin dirs exist                  ./plugins/<name>/ present (mono only)
    M10 plugin.json known fields only           no unsupported key e.g. skills (claude-plugin-jira#65)
    M11 skills at repo-root skills/             1 repo = 1 plugin — any mono layout FAILs
                                                (1 plugin → convert to single; 2+ → split repos)

  Recommended (R1-R8, R10-R14 — missing → WARN)
    R1  docs/skill-guides/<skill>.html         per-skill guide
    R2  docs/skill-output/<skill>-usage.{html,md}  per-skill usage sample
    R3  README is "Simple"                     links into docs/, not too long
    R4  naming consistency                     name: bare, == directory basename
    R5  per-skill README guide+usage links     README links both for each skill
    R6  marketplace $schema declared           top-level "$schema" for LSP/IDE
    R7  listing metadata                       description + object plugin homepage
    R8  README add-URL hint                    prefer raw marketplace.json over .git
    R10 no symlinks in skill trees             Hermes tap / Windows clones reject them
    R11 no duplicate skill names across plugins  flat namespace in non-Claude harnesses
    R12 harness manifests exist                gemini-extension.json, .codex-plugin/, .hermes-plugin/
    R13 harness manifests agree                name + version == .claude-plugin/plugin.json
    R14 AGENTS.md links CLAUDE.md              symlink, or a file that names it

M5/M6, M7/M8 and R1-R8 are mode-independent (M11/R10 look at the mode) — only the M2/M3/M4/M9/M10 check
paths and skill discovery differ between modes. Each item reports PASS / WARN /
FAIL / N/A. N/A means the subject does not exist (e.g. a plugin with 0 skills →
R1/R2/R5 are N/A; M9 → N/A in single mode; M11 → N/A with 0 plugin roots; R11 → N/A with ≤1 plugin root; R13 → N/A with no harness manifest; R14 → N/A with no AGENTS.md/CLAUDE.md; M10 → N/A when no valid plugin.json).

Verdict rule: computed by `lib/structure_check.sh`'s own `SUMMARY` line, folded
with R3's judgment call per SKILL.md Step 3. The "structure-check PASS !=
install/runtime success" disclaimer: see references/report-template.md (owned
there, not restated here).

Examples:
  /packaging:structure-check
  /packaging:structure-check ../claude-plugin-visuals
  /packaging:structure-check ../superpowers --single
  /packaging:structure-check . --mono
  /packaging:structure-check help

Sister skill:
  /packaging:structure-refactor   — fix the structure this audit reports
                                         (dry-run by default, --apply to write)

Not this skill:
  /authoring:skill-check   — audit a SKILL.md's content quality (Progressive Disclosure)
  /authoring:sh-check      — audit a shell script's quality
