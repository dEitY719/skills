# claude-plugin Standard Structure — spec SSOT (embedded copy)

Standard directory layout for a **claude-plugin marketplace repo** (e.g.
`claude-plugin-visuals`). This file is the SSOT for the layout spec — kept
embedded here (rather than pointing at an external design doc) so the skill
installs independently of any other repo.

`structure-check` evaluates against it (read-only). `structure-refactor`
edits a repo toward it (dry-run / `--apply`). Plugins and skills are
discovered **dynamically** by directory scan — the spec is abstract, never
repo-specific.

## Layout modes

The official plugin spec allows two layouts, and both are still **detected**.
**Owner policy: 1 repo = 1 plugin, skills at the repo-root `skills/<s>/`** —
so `single` is the only passing layout and any `mono` layout FAILs M11
(below). `single` is also the more common shape in the wild (Superpowers,
most OSS/personal plugins); `mono` is what `anthropics/claude-code` uses to
bundle 13 plugins.

| | `mono` | `single` |
|---|---|---|
| marketplace `source` | `"./plugins/<name>"` | `"./"` |
| plugin roots | each `plugins/<p>/` | repo root `./` (exactly 1) |
| skill path | `plugins/<p>/skills/<s>/` | `skills/<s>/` |

A **plugin root** is the directory holding the plugin manifest
(`.claude-plugin/plugin.json`) and `skills/`. Defining M3/M4/R1/R2/R4/R5
over the *plugin-root set* makes them mode-agnostic — only "how the
plugin-root set is computed" differs between modes (Approach C, dEitY719/dotfiles#914).

### Golden layout — mono

```
.
├── .claude-plugin/marketplace.json      # exists + valid JSON       (M1)
├── plugins/<plugin>/                     # plugin root
│   ├── .claude-plugin/plugin.json       # exists + valid JSON       (M3)
│   └── skills/<skill>/SKILL.md          # exists + name/description (M4)
├── docs/skill-guides/                   # directory exists          (M5)
├── docs/skill-output/                   # directory exists          (M5)
└── README.md                            # exists                    (M6)
```

### Golden layout — single

```
.                                         # repo root IS the plugin root
├── .claude-plugin/
│   ├── marketplace.json                 # exists + valid JSON, source "./" (M1)
│   └── plugin.json                      # exists + valid JSON       (M3)
├── skills/<skill>/SKILL.md              # exists + name/description (M4)
├── docs/skill-guides/                   # directory exists          (M5)
├── docs/skill-output/                   # directory exists          (M5)
└── README.md                            # exists                    (M6)
```

## Mode detection (priority order — first match wins)

1. **`--single` / `--mono` flag** → forced override (highest authority).
2. **`marketplace.json` `plugins[].source`** → `"./"` (or `"."`) ⇒ single,
   `"./plugins/.."` (or bare `"plugins/.."`) ⇒ mono — the leading `./` is
   optional, matched leniently (most authoritative *signal* when unflagged).
3. **Filesystem fallback** → `plugins/*/` exists ⇒ mono; root
   `.claude-plugin/plugin.json` exists ⇒ single.
4. **Still ambiguous** → default `mono`, header notes `(mode: mono, 추정)`.

A forced override is honored even when wrong — it means "score *as* this
mode". An invalid combo (e.g. `--mono` with no `plugins/`) then yields a
normal M2 FAIL, never a silent skip.

## Mandatory items by mode (FAIL when missing)

IDs, counts, and validation logic are identical across modes — only the
checked **path** changes (M5/M6 are mode-independent).

| ID | Item | mono path | single path |
|----|------|-----------|-------------|
| M1 | marketplace.json valid | `.claude-plugin/marketplace.json` | **same** |
| M2 | ≥1 plugin root | `plugins/` has ≥1 plugin | root `.claude-plugin/plugin.json` exists (=1 root) |
| M3 | each plugin.json valid | `plugins/<p>/.claude-plugin/plugin.json` | root `.claude-plugin/plugin.json` |
| M4 | each SKILL.md valid | `plugins/<p>/skills/<s>/SKILL.md` | `skills/<s>/SKILL.md` |
| M5 | docs dirs exist | `docs/skill-guides/` AND `docs/skill-output/` | **same** |
| M6 | README.md | `README.md` | **same** |
| M7 | each `plugins[]` element resolves to a source | `.claude-plugin/marketplace.json` | **same** |
| M8 | each source has a valid shape | `.claude-plugin/marketplace.json` | **same** |
| M9 | declared mono plugin dirs exist on disk | `plugins/<name>/` per source | N/A (single) |
| M10 | plugin.json has only known top-level fields | `plugins/<p>/.claude-plugin/plugin.json` | root `.claude-plugin/plugin.json` |
| M11 | skills at the repo-root `skills/` | always FAIL (N/A with 0 plugin roots) | PASS |

FAIL conditions: M1/M3 → missing or invalid JSON; M2 → 0 plugin roots;
M4 → missing or frontmatter lacks `name`/`description`; M5 → either dir
missing; M6 → missing; M7-M9 → see "marketplace source integrity" below;
M10 → see "plugin.json known fields" below; M11 → see "repo-root `skills/`
location" below.

## marketplace `plugins[].source` integrity (M7-M9, dEitY719/dotfiles#1084)

Claude Code (confirmed on 2.1.198, unchanged as of 2026-09 / 2.1.263 — no
`/plugin install` source-inheritance change has been reported since) does
**not** inherit a marketplace top-level `source` into a plugin at install
time — each `plugins[]` element must carry its own source, or `/plugin
install` fails with *"This plugin uses a source type your Claude Code
version does not support"* (claude-plugin-jira#61). A
structure audit that stopped at M6 passed such a repo, which then misled the
diagnosis (claude-plugin-jira#63). M7-M9 close that gap. They evaluate only
when M1 passes (marketplace parses) and ≥1 plugin is listed; otherwise **N/A**
(M1/M2 own those FAILs — never double-count).

**M7 — each `plugins[]` element resolves to a source.**
- A bare **string** element (`"./plugins/foo"`, `"./"`) **is** the source
  (shorthand) → satisfied.
- An **object** element MUST carry its own `source` key → missing it is the
  claude-plugin-jira#61 shape → **FAIL**.

**M8 — each resolved source has a valid shape** (mono/single common). Valid:
- local path string: `"."` / `"./"` / `"plugins/<name>"` / `"./plugins/<name>"`;
- git-URL object: `{ "source": "url", "url": "<non-empty ….git>" }`.

  Any other shape (e.g. an object whose `source` is a raw `https://…` URL with
  no `url` field) → **FAIL**. Elements with no resolvable source are M7's
  concern and are skipped here (never a double FAIL). The mode-shape combination
  itself is **not** a FAIL — a mono repo may legitimately use remote URL sources
  — so M8 never re-flags a valid remote setup (claude-plugin-jira#63 misdiagnosis guard).

**M9 — mono only: each declared local plugin dir exists.** For every source of
the form `./plugins/<name>` (or `plugins/<name>`), `plugins/<name>/` must exist
on disk. A declared-but-absent directory (typo/misconfig) → **FAIL**. Remote
(url-type) sources have nothing local to verify and are skipped; a mono repo
whose sources are all remote → **N/A**. In `single` mode M9 is **N/A** (no
`plugins/` layout).

## plugin.json known fields (M10, dEitY719/dotfiles#1084)

M7-M9 catch marketplace-level source problems; **M10 catches the plugin.json
level.** A third real case (claude-plugin-jira#65) installed cleanly but Claude
Code rejected the manifest at **load** — `/plugin` Errors tab showed
*"Plugin … has an invalid manifest … Validation errors: skills: Invalid
input"* — so none of the plugin's skills loaded despite `enabledPlugins` being
true. Cause: a custom `skills` array in `plugin.json`. The runtime auto-scans
`skills/`, so the field is unnecessary **and** schema-invalid; lenient plugins
(`aws-login`, `ds-skills`) omit it entirely.

**M10 — every plugin.json top-level key is in the known-field whitelist.**
Known fields (Claude Code manifest schema; last verified 2026-09 against CC
2.1.263, unchanged since the check was introduced):

```
name (required), version (required), description, author,
homepage, repository, license, keywords
```

Any key outside this set → **FAIL** (e.g. the `skills` array above). `skills`
is the classic trap: it looks supported because it matches the auto-scanned
folder name, so authors add it by hand. Evaluated per plugin root over the same
root set as M3; a missing/invalid plugin.json is M3's concern (skipped here),
and no plugin root with a valid manifest → **N/A**. The whitelist SSOT ships
with this plugin at `lib/structure_check.sh`'s `KNOWN_PLUGIN_JSON_FIELDS` —
bump it (with a "last verified" date) on each Claude Code manifest-schema
change.

## Repo-root `skills/` location (M11)

**Policy: 1 repo = 1 plugin, skills at the repo-root `skills/<s>/`** (the
`anthropics/skills` / `obra/superpowers` shape; Hermes tap's default `path`
is `skills/`, and `npx skills` / Codex-style harnesses look there too).

**M11** — `single` mode → **PASS**. `mono` with exactly one plugin root →
**FAIL**, detail `convert to single: marketplace source "./", move
plugins/<p>/skills → skills/, plugin.json → .claude-plugin/ (no skills field —
M10)`. No `skills` array is needed after the move (the root `skills/` is
auto-scanned) and adding one to `plugin.json` is an M10 FAIL. `mono` with two
or more plugin roots → **FAIL**, detail `split into one repo per plugin, each
with root skills/ (<plugin roots>)`. `mono` with zero plugin roots → **N/A**
(M2 owns it). `structure-refactor` auto-fixes M11 only for mono with exactly
one plugin root (mono→single conversion); 2+ roots need a human split.

## Recommended items (WARN when missing)

| ID | Item | WARN condition |
|----|------|----------------|
| R1 | per-skill `docs/skill-guides/<skill>.html` | that file missing |
| R2 | per-skill `docs/skill-output/<skill>-usage.{html,md}` | both missing |
| R3 | README is "Simple" | heuristic violated (below) |
| R4 | naming consistency | SKILL.md `name:` contains a colon, OR differs from the skill directory basename |
| R5 | per-skill README guide+usage links | README missing the guide OR the usage link for a skill |
| R6 | marketplace `$schema` declared | `marketplace.json` lacks a top-level `$schema` |
| R7 | listing metadata | no top-level `description`, OR an object plugin lacks `homepage` |
| R8 | README add-URL hint | a `/plugin marketplace add` example uses a `.git` clone URL |
| R10 | no symlinks in skill trees | any symlink under a plugin root's `skills/`, or (mono) under the repo-root `skills/` |
| R11 | no duplicate skill names across plugins | the same `<skill>` basename under two different plugin roots |
| R12 | harness manifests exist | a plugin root lacks `gemini-extension.json`, `.codex-plugin/plugin.json` or `.hermes-plugin/plugin.yaml` |
| R13 | harness manifests agree | a present harness manifest's `name` or `version` differs from `.claude-plugin/plugin.json` |
| R14 | `AGENTS.md` links `CLAUDE.md` | `CLAUDE.md` exists and `AGENTS.md` is missing, or neither a symlink to it nor a file naming it |

**R3 README "Simple" heuristic** — PASS only if all hold; any miss → WARN:
- at least one link into a `docs/` sub-document (evidence of progressive split);
- body not excessively long (guide: ≤ ~200 lines excluding code blocks);
- a skill-description section exists (mentions `plugins`/`skills`).

**R4 naming rule** — a marketplace repo's plugin supplies the namespace at
invocation time, so `name:` must be the **bare** skill-directory basename:
directory `structure-check` ↔ `name: structure-check`, invoked as
`/<plugin>:structure-check`. A colon in `name:`, or a `name:` that differs
from the directory basename → **WARN**. SSOT:
`authoring-skills/skills/skill-check/references/naming-convention.md`
→ "Exception: marketplace repos use the bare form"; its test for *is this a
marketplace repo* — a root holding `.claude-plugin/plugin.json` — is the
plugin-root discovery M3/M4 already performs (above), so no new detection is
needed. R4 is a local preview of the CI gate in
`harness-skills/.github/workflows/skill-check.yml` ("Skill frontmatter name
matches its directory"), but strictly weaker: R4 WARNs on any repo, whereas the
gate hard-fails the build and only in repos that call that reusable workflow.
Nothing keeps the two in step — passing R4 is not proof of passing the gate.

**R5 per-skill README link rule** — for each discovered skill `<s>`,
`README.md` must contain **both**:
- a link to `skill-guides/<s>.html`, **and**
- a link to `skill-output/<s>-usage.{html,md}`.

Matching is by path-string presence in the README body — relative
(`skill-guides/<s>.html`) or Pages absolute URL both count. Any skill
missing either link → **WARN**. This pairs with R1/R2 (which check that
the files *exist*) to assert the files are *also actually surfaced* in the
README — completing the "standard" the developer relies on (see
`claude-plugin-visuals/README.md`). Reuses the Step 2 dynamic skill list,
so no extra scan. R3's "Simple" heuristic only requires *one* `docs/` link
anywhere, so it cannot catch a per-skill link gap — R5 does.

**R6 `$schema` rule** — `marketplace.json` should declare a top-level
`"$schema"` (e.g. `https://anthropic.com/claude-code/marketplace.schema.json`)
so editors/LSP can validate and autocomplete it. Missing → **WARN** only (no
runtime impact). **N/A** when the marketplace is unreadable (M1 owns that).

**R7 listing-metadata rule** — a top-level `description` and, for each
**object** plugin, a `homepage` improve marketplace-UI listing quality.
Missing description, or any object plugin lacking a non-empty `homepage`,
→ **WARN**. String-form plugin elements have nowhere to carry `homepage`, so
they are exempt. **N/A** when the marketplace is unreadable.

**R8 add-URL hint** — when `README.md` contains a `/plugin marketplace add
<URL>` example, prefer the raw `.claude-plugin/marketplace.json` URL (no local
clone needed — the claude-plugin-jira#61 success pattern) over a `.git` clone URL. A `.git`
example → **WARN**; a raw-`marketplace.json` (or other) URL → **PASS**; no
add example, or no README → **N/A** (both forms are valid — this is a nudge,
not a hard rule).

**R10–R11 multi-harness rules** — Claude Code namespaces skills per plugin and
installs from any layout; other harnesses (Hermes Agent, `npx skills`,
Codex-style) do not. These two are WARN only: a Claude-Code-only repo never
FAILs on them, and the verdict rollup is unchanged. (The repo-root `skills/`
location rule is mandatory: M11.)

**R10 no symlinks in skill trees** — `find <root>/skills -type l` over every
plugin root, plus the repo-root `skills/` in `mono` mode (the "root `skills/`
symlink workaround" shape). Any hit → **WARN**, detail lists the paths
relative to the repo. Harmless for a Claude Code local install, but the Hermes
GitHub tap rejects mode `120000` entries, a Windows clone
(`core.symlinks=false`) turns them into text files, and Hermes resolves `../`
relative paths from the link location. Symlinks outside skill trees (e.g. a
root `AGENTS.md -> CLAUDE.md`) are not checked. No skill tree at all → **N/A**.

**R11 no duplicate skill names across plugins** — Hermes/Codex/OpenCode share
one flat skill namespace; Hermes refuses to load an ambiguous name. The same
skill basename under two plugin roots → **WARN**, detail
`<skill> (<root1> <root2>)` for the first duplicate. One plugin root or fewer →
**N/A** (duplicates within one plugin are impossible on a filesystem).
Cross-repo duplicates are out of scope for a single-repo audit.

**R12-R14 harness-manifest rules** — the other harnesses install from their
own manifest, not `.claude-plugin/`. WARN only, so a Claude-Code-only repo
never FAILs; the verdict rollup is unchanged.

**R12 harness manifests exist** — every plugin root carries
`gemini-extension.json`, `.codex-plugin/plugin.json` and
`.hermes-plugin/plugin.yaml`. Any missing → **WARN**, detail lists the
missing paths relative to the repo. No plugin root → **N/A** (M2 owns it).

**R13 harness manifests agree** — for each present R12 manifest, top-level
`name` and `version` equal those of the same root's
`.claude-plugin/plugin.json` (`plugin.yaml` is read as flat `key: value`
lines, trailing `# comment` and quotes stripped). First mismatch → **WARN**,
detail `<path> <field> (<got> != <want>)`, `<none>` for an unreadable value. No valid `plugin.json` or no harness
manifest present → **N/A** (R12 owns the absence).

**R14 `AGENTS.md` links `CLAUDE.md`** — at the repo root, `AGENTS.md` is a
non-dangling symlink whose target's basename is `CLAUDE.md`, or a regular file that names
`CLAUDE.md`, so every harness reads one context document. A symlink
elsewhere, a file without the link, or `CLAUDE.md` with no `AGENTS.md` →
**WARN**. Neither file present → **N/A**.

## N/A rule

When the subject of a check does not exist, the check is **N/A**, not FAIL.
Examples: a plugin with 0 skills → R1/R2/R5 are N/A for that plugin; with no
**plugin roots** M3 is N/A and with no skills anywhere M4 **and R5** are N/A —
M2 still carries the single "no plugin root" FAIL, so the absent subject is
never double-counted as a second FAIL. This holds per mode: in `single` a
missing root `.claude-plugin/plugin.json` means 0 plugin roots, so M2 FAILs
and M3/M4 are N/A — exactly mirroring mono's "0 plugins" case. R5 is
per-skill: with no skills there is no link to require, so it is N/A (never
FAIL).

## Summary verdict

`lib/structure_check.sh` computes and owns the verdict-rollup rule (its own
`SUMMARY` line) over the checks it runs; `references/report-template.md` →
"Summary line" renders it (folding in R3 per SKILL.md Step 3) — not restated
here.
