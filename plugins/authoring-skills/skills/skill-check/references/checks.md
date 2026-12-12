# Skill Quality Checks

Twenty checks, each rated PASS / WARN / FAIL / N/A.

---

## Structure Checks (1–5)

### Check 1: Line Count
PASS ≤ 100 | WARN 101–150 | FAIL > 150
Every line over 100 is a candidate for `references/` extraction.

### Check 2: Progressive Disclosure Structure
PASS — workflow phases only in SKILL.md; detail in `references/`
WARN — mostly workflow but some templates/tables inline
FAIL — large reference content embedded directly in SKILL.md

### Check 3: Frontmatter Validity
Look for: `name` present, `description` present, only known attributes present.
Known attributes: `name`, `description`, `allowed-tools`, `compatibility`,
`metadata`, `user-invocable`, `argument-hint`, `disable-model-invocation`, `license`,
`allowed_domains`.
**`allowed_domains`**: a non-empty list of literal hostnames (no wildcards, URLs,
ports or whitespace; IDNs in punycode) that scopes the skill's outbound network
access; it pairs with `compatibility.network: required`. Security scanners read
it from frontmatter, so never recommend moving it into body prose.
**Naming**: read `references/naming-convention.md` — `category:action` colon
form is the SSOT convention and reports as PASS, not WARN. Folder/name
kebab-vs-colon mismatch is also PASS when folder is the kebab form of the
colon name (e.g., `name: gh:pr` + folder `gh-pr/`).
PASS — valid | WARN — minor issues | FAIL — missing fields or unknown attributes

### Check 4: References Directory Usage
PASS — `references/` exists with focused files, each referenced from SKILL.md
WARN — `references/` exists but not clearly triggered from SKILL.md body
FAIL — SKILL.md > 100 lines AND no `references/` directory

### Check 5: Output Report Defined
PASS — output format with example clearly defined
WARN — output described but vague
FAIL — no output format defined

---

## UX Quality Checks (6–12)

### Check 6: Help Flag Pattern
PASS — `-h`/`--help`/`help` arg → reads `references/help.md` verbatim, then stops. No API calls.
WARN — help exists but inline (not in `references/help.md`) or not verbatim
FAIL — no `-h`/`--help`/`help` support at all

### Check 7: Step Structure
PASS — execution steps numbered (Step 1, Step 2, …) with explicit stop-on-error policy
WARN — steps described but unnumbered, or no stop-on-error policy stated
FAIL — no clear execution flow
N/A — skill is a single read-only lookup (no multi-step execution)

### Check 8: Options Documentation
PASS — all accepted options in a table: Option | Description | Default
WARN — options listed but missing defaults or described in prose only
FAIL — options accepted but not documented
N/A — skill takes no arguments or options

### Check 9: Verdict Output
PASS — final output has explicit `[OK]`/`[FAIL]` verdict + structured key-value pairs
WARN — success/failure indicated but unstructured (plain prose)
FAIL — no explicit verdict in output
N/A — skill is purely informational (no action outcome to report)

### Check 10: Next-action Hint
PASS — success report includes next steps, follow-up commands, or teardown
WARN — partial guidance (mentions what comes next but no concrete commands)
FAIL — output ends without any guidance on what to do next
N/A — skill is terminal (no natural follow-up action exists)

### Check 11: No Emojis
PASS — no emoji glyphs in SKILL.md body or `references/*.md`
FAIL — emoji present AND the skill's allowlist key is NOT in
`references/allowed-emoji-skills.txt`
N/A — the key IS in the allowlist (`[N/A] allowlisted in references/allowed-emoji-skills.txt`)
WARN — allowlist file missing, or an allowlist entry resolves to nothing in the
audited scope (see "Stale entries" below), or a symlinked dir or `*.md` file under
`references/` went unscanned (see "Symlinks" under Checks 17–18;
it turns a PASS into WARN; an allowlisted N/A stays N/A with the note).
Degrade rather than block;
authoring:skill-check stays read-only.

Rationale: CLAUDE.md "No emojis anywhere" policy with one exception — the
`ai-metrics` footer's `📊 👤 🤖` glyphs inside `<details>` / `<!-- ai-metrics -->`
blocks (dEitY719/dotfiles#317 F-2, PR #320, #367 wrapper).

Detection: the enforcing gate is
`dEitY719/harness-skills/.github/workflows/skill-check.yml`, so it owns the
definition and this rubric quotes it rather than restating a second range:

```python
def is_emoji(ch):
    cp = ord(ch)
    return 0x1F000 <= cp <= 0x1FAFF or cp == 0xFE0F
```

`U+2600-U+27BF` sits below the range on purpose, so the BMP symbol block —
`✓ ✗ ✅ ❌` and the rest of it — is out of scope for this ban rather than
adjudicated glyph by glyph. `U+FE0F` counts, so a text-presentation glyph plus a
variation selector (`⏸️` = U+23F8 U+FE0F) is caught. The `U+1FAFF` upper bound
keeps plane-2 CJK extension ideographs from reading as emoji. The test is per
character, matching the gate: a ZWJ or skin-tone sequence trips on its base
codepoint, so sequences need no separate rule.

Allowlist key resolution: the key is `<plugin>:<skill>`.

- `<plugin>` — the `name` field of the audited repo's
  `.claude-plugin/plugin.json`. Read it; never infer it from the path. No such
  manifest (a personal skills tree, or a lone skill directory) means there is no
  plugin to qualify with: fall back to the pre-split key — frontmatter `name:`
  as written, colon form converted to hyphens, else the directory basename — and
  say so in the output, because the collision guard below is not in force on
  that path.
- `<skill>` — frontmatter `name:`, falling back to the SKILL.md directory
  basename when absent. In a marketplace repo `name:` must be bare (a colon
  there is a hard CI failure, `skill-check.yml`: `name must be bare, not
  namespaced`), so in practice the two agree — which is exactly why the *key*
  cannot be bare too.

A bare key in this repo's allowlist is invalid and must be reported as one — the
fallback above is a reader for manifest-less trees, not a licence to write bare
keys here. `create` resolves to three different skills — `gh-issue:create`,
`gh-pr:create`, `packaging:create` — so a bare `create` would silently exempt
all three when only two earn it.

Stale entries: an entry whose `<plugin>` matches a repo in the audited scope but
whose `<skill>` directory does not exist there is stale — report it as a WARN
naming the key. Entries for plugins outside the audited scope are out of reach,
not stale: when auditing one repo, do not flag the other repos' entries. Without
this state a full allowlist and an empty one look identical, which is how every
key survived the repo split unnoticed.

Allowlist: `skills/skill-check/references/allowed-emoji-skills.txt` — one key
per line, `#` comments allowed, blank lines ignored. Each entry must carry an
inline rationale comment. This file governs the rubric only; CI exemptions are
separate `allow-emoji-paths` entries in each repo's
`.github/workflows/validate.yml`, and neither implies the other.

FAIL output: list up to 5 matched files+lines and append the guidance
`Remove emoji or add to references/allowed-emoji-skills.txt with rationale`.

---

### Check 12: Executable Procedure Extraction
Audit whether executable, repeatable procedures are still trapped in prose
instead of being extracted into `lib/*.sh` or `lib/*.py`.

| Result | Criteria |
|---|---|
| PASS | deterministic/repetitive procedures are already delegated to helpers, or the skill is genuinely judgment-heavy |
| WARN | at least one candidate helper is still described in prose, but the risk is limited and the remediation is straightforward |
| FAIL | the skill relies on prose for multi-step fallback, repeated command sequences, parsing/validation, aggregation, or reproducible artifact generation |
| N/A | pure reference or policy skill with no executable procedure to extract |

Heuristics to look for:

- multi-step try/retry/fallback instructions written only in prose
- deterministic output generation steps without a helper
- the same command sequence repeated across steps or references
- parsing, validation, normalization, or aggregation logic explained but not coded

WARN/FAIL remediation must name a concrete helper candidate, its expected
inputs/outputs, and a direct call pattern such as
`bash skills/<name>/lib/<script>.sh` or
`python skills/<name>/lib/<script>.py`.

`authoring:skill-check` extracts its own nine mechanical checks (1, 11, 13
shape, 14, 15, 16, 17, 18, 20) plus the score/verdict arithmetic this way:
`skills/skill-check/lib/skill_check.sh` — usage, the full I/O contract, and
exit codes are documented in that script's own header. Invoked from Step 2.

---

## Model Recommendation Check (13)

### Check 13: Model Recommendation Metadata
Read `references/model-recommendation.md` (rubric SSOT) for the full schema,
tier rubric, migration gate, and compatibility policy. This check is
**read-only — it recommends a tier, never switches models or writes files**
(dEitY719/dotfiles#809).

Detect `metadata.model_recommendation` in the SKILL.md frontmatter:

| Result | Criteria |
|---|---|
| PASS | valid `tier` (haiku/sonnet/opus) + `reason` + compatibility (`claude` and `non_claude`) all present |
| WARN | `tier` present but `reason` or compatibility missing — OR metadata absent while the migration gate is open (gate state = `MIGRATION_COMPLETE` in `references/model-recommendation.md`) |
| FAIL | disallowed `tier` value — OR metadata absent after the migration gate closes (gate state = `MIGRATION_COMPLETE` in `references/model-recommendation.md`) |
| N/A | skill explicitly disables model invocation (`disable-model-invocation: true`) |

On WARN-for-absence, suggest the migration command from
`references/model-recommendation.md` Section 3. On FAIL-for-tier, print the
allowed values `haiku | sonnet | opus`.

**Recommended tier (always reported, even when metadata exists):** apply the
Section 2 rubric to the audited skill and report the recommended tier with a
one-line rationale. When metadata is present, note agreement or mismatch with
the declared `tier`.

**Composite skills (F-5 / F-6):** when the SKILL.md body invokes other skills
(`/gh-*`, `gh:*`, `Skill(<name> ...)` patterns), build a 1-depth Sub-skill Model
Plan — read each sub-skill's declared `tier`, mark missing ones `unknown` (WARN),
and report it **separately from this skill's own tier** (see report-template.md).
Recursion is 1-depth by default; `--deep-subskills` opts into deeper traversal
(it was `--recursive` before that flag came to mean multi-repo batch mode).

---

## Security & Policy Alignment Checks (14–15, 19)

These three checks pre-empt findings that external security scanners (e.g. an
org's AgentToolbox scanner) raise against published skills. All are
**read-only — they flag a policy gap, never edit files** (audit-only invariant).
Check 19 is numbered after the portability checks so ids 1–18 stay stable.

**Why a single LOW finding matters — the scanner's verdict rule.** A scanner
built on the public `cisco-ai-skill-scanner` maps a skill's findings to one
verdict:

| Findings | Verdict |
|---|---|
| any CRITICAL / HIGH | `failed` |
| any MEDIUM / LOW | `flagged` (no Verified badge) |
| none, or INFO only | `verified` |

Only per-skill findings count; cross-skill findings (e.g.
`CROSS_SKILL_SHARED_URL`) do not affect the verdict. So one LOW or MEDIUM
finding is enough to block Verified, and one HIGH fails the skill outright.
These checks approximate a few of the scanner's rules; they are not a copy of
its signature lists, which drift with scanner versions. The scanner itself is
the source of truth — `references/report-template.md` Next Actions shows how
to run it.

### Check 14: License Declaration
Cross-check frontmatter `license` against the repo-root `LICENSE` file.

| Result | Criteria |
|---|---|
| PASS | frontmatter declares a `license` field |
| WARN | no `license` in frontmatter BUT a `LICENSE` file exists at the repo root → suggest "add `license: <SPDX>` to frontmatter" (pre-empts scanner `MANIFEST_MISSING_LICENSE`) |
| N/A | repo has no `LICENSE` file (private/experimental skill — nothing to align with) |

Repo root: walk up from the SKILL.md until a `LICENSE`/`LICENSE.md`/`LICENSE.txt`
or a `.git` directory is found; the LICENSE check is relative to that root.
On WARN, recommend a concrete SPDX identifier when the LICENSE is recognizable
(e.g. `license: MIT`), else `license: <SPDX>`.

### Check 15: Capability Declaration Consistency
Scan every `*.sh` / `*.py` anywhere under the skill directory, recursively —
`lib/`, legacy `scripts/`, top-level files, and package directories such as
`<pkg>/constants.py` alike — for network-capability signals and compare against
the `compatibility.network` declaration. Skipped: `tests/`, `__pycache__/`,
`.git/`, `node_modules/` and virtualenv (`.venv/`, `venv/`, `site-packages/`)
directories, plus self-test/fixture files
(`*selftest*`, `*selfcheck*`, `test_*`, `*_test.*`). 1st-scope is **network only** — the
capability the external scanner actually flags
(`TOOL_ABUSE_UNDECLARED_NETWORK`).

**Undeclared destinations.** Every literal `http(s)://<host>` in those helpers
must also be named somewhere in the skill's own SKILL.md (body prose, or the
`allowed_domains` frontmatter list — Check 3) — the scanner reports an unnamed
one as `UNDECLARED_NETWORK_DESTINATION` (LOW). Loopback (`localhost`,
numeric `127.x.x.x` and `0.0.0.0`) and the reserved `example.com` /
`example.org` / `example.net` domains (and their subdomains) are not
destinations and are ignored, as are dotless placeholders such as
`https://host/...` in a comment. Only a numeric `127.` host is loopback:
`127.evil.io` is a real host and is checked.
A host counts as named only as a whole host token: `sub.acme.io` or
`notacme.io` in SKILL.md does not name `acme.io`.

Network signals: imports of `requests` / `httpx` / `urllib` / `http.client` /
`socket` / `aiohttp`, or explicit MCP/HTTP call patterns (e.g. `curl`, `wget`,
`fetch(`, `http(s)://` request construction).

| Result | Criteria |
|---|---|
| PASS | no network signal found, OR network is used AND `compatibility.network` is declared — and every literal helper host is named in SKILL.md |
| WARN | network signal present BUT no `compatibility.network` declaration → suggest "scripts use the network — declare `compatibility.network: required`"; OR a helper host is not named in SKILL.md → the note lists each host with the first helper file it appears in; suggest documenting the destination in SKILL.md (or dropping the call); OR a symlinked dir, or a symlinked `*.sh`/`*.py` file, in the skill went unscanned — this turns a PASS or N/A into WARN (see "Symlinks" under Checks 17–18) |
| N/A | skill ships no executable scripts (pure-prompt skill — nothing to scan) |

Extension note: filesystem-write and subprocess capabilities follow the same
detect-vs-declare pattern; 1st scope is intentionally network-only because that
is what the scanner flags today. `CROSS_SKILL_SHARED_URL` (multiple skills
sharing one external domain) is **out of scope** — it requires cross-file
analysis, while `authoring:skill-check` audits a single SKILL.md.

### Check 19: Credential-to-Network Flow
Model-judged, **WARN-only**. Read the same helper set Check 15 scans and trace
whether a secret value — read from the environment, a config file, or a
credentials file (names like `TOKEN`, `KEY`, `SECRET`, `PASSWORD`, `PAT`) —
reaches a network call's headers, body, or URL. The scanner reports that as
`CORRELATED_SENSITIVE_NETWORK_FLOW` (HIGH), which on its own makes the skill
`failed`. Give extra weight to a plain `http://` destination: there the
credential leaves the machine unencrypted.

| Result | Criteria |
|---|---|
| PASS | helpers make network calls, and no credential value reaches one — or each such flow is necessary, sent only on the call that needs it, over TLS with verification on, to a destination named in SKILL.md |
| WARN | a credential reaches a network call it is not needed for (e.g. a reachability probe), over plain `http://`, with TLS verification disabled, or to a destination SKILL.md does not name — the note names `file:line` and the credential source |
| N/A | no helper makes a network call: Check 15 found no network signal or no helpers, or every signal line, read in full, is not a call (e.g. a detection regex or a comment). A URL, import, or command string later run indirectly (`eval`, `subprocess`, a wrapper) still counts as a call. A `compatibility.network: none` declaration is neither required nor sufficient |

**How to fix**: send the credential only on the call that requires it (drop
it from health or reachability probes), keep TLS verification on, and name the
destination in SKILL.md. Fix the flow itself; never restructure code merely to
stop a scanner from recognising it.

`skill_check.sh` cannot decide this — it takes the result as the eleventh
judgment (`j19`), rejects `FAIL` for it, and rejects the pre-Check-19
ten-result form (exit 2) instead of shifting results onto the wrong check.

---

## Context Budget Check (16)

Skill descriptions are loaded into every session's `available_skills` listing,
so their combined length is a per-session context cost. Codex/Kimi cap that
listing at roughly 2% of context (~5,440 characters across **all** installed
skills); this repo's own CI (`.github/workflows/validate.yml`) enforces the
same budget across every installed skill. Check 16 keeps one description
inside its share of that budget. Read-only — it reports the overage, never
edits the file (audit-only invariant).

### Check 16: Description Length
Count the frontmatter `description` in **characters, not bytes** — Korean
trigger phrases are 3 bytes per glyph, so byte counting over-reports by ~3x and
would fail every bilingual description. Fold a multi-line (`>-`) description to
one whitespace-normalised line first, stopping at the next top-level key so
`metadata` / `compatibility` / `allowed-tools` are never counted as description
text.

| Result | Criteria |
|---|---|
| PASS | <= 250 characters, OR 251–400 with a justifying comment (see below) |
| WARN | 251–400 characters with no justifying comment — add one, or shrink the description |
| FAIL | > 400 characters — move the detail out (see below) |
| N/A | no `description` in frontmatter (Check 3 already reports that as FAIL) |

**Justifying comment**: a frontmatter line matching
`^[[:space:]]*#.*[Cc]heck[ -]?16([^0-9]|$)` (a `#` comment mentioning
"Check 16", case-insensitive, space or hyphen before the number, and the
`16` not immediately followed by another digit — so a workflow-run ID like
"check-1601" or a section title like "Check 160" cannot false-match)
anywhere between the `---` delimiters — the sibling skills below put it
right above `description:`, but adjacency to `description:` is not
required, the same "skim the whole frontmatter" tolerance Check 15 already
gives a human auditor. Once one is present the 251–400 band reports PASS
with a note, not WARN; the check still measures length only, so a comment
does not excuse going over 400.

**Keep in the description** — it exists to make the skill trigger:
- trigger phrases in both Korean and English
- negative triggers (`Do NOT use for X — use Y instead`), kept short

**Move it out** — this is what pushes a description past 400:
- option/flag semantics → `references/help.md` / `references/options.md`
  (Check 8 already requires an options table there)
- behaviour detail (`Idempotent`, `auto-detected`, warning conditions) →
  SKILL.md Step sections
- sister-skill cross-references (`Sister skills: ...`) → a Related Skills line
  in the SKILL.md body

Executable mirror: `skills/skill-check/lib/skill_check.sh` Check 16 (see Check
12 above), self-tested by `skills/skill-check/lib/selftest.sh`. Keep the
thresholds identical between that script and the table above.

**This check measures length only.** A description can pass Check 16 and still
have stopped triggering — that is the failure mode dEitY719/dotfiles#1411's
diet risked and dEitY719/dotfiles#1417 had to measure separately. Trigger
accuracy is out of scope for a read-only audit (it costs API budget per query),
so it lives in a manual harness instead:
`references/trigger-eval-procedure.md` (the harness script that procedure
describes is not shipped in this repo — see that file's note). Run it when a
description is shrunk, when a skill is renamed, or when a competing pair's
boundary wording changes.

---

## Portability Checks (17–18)

Claude Code installs a whole plugin, so every skill below works there today.
Other harnesses do not: a Hermes Agent GitHub tap or `npx skills add` copies
**one skill directory**, and Hermes substitutes only `${HERMES_SKILL_DIR}` /
`${HERMES_SESSION_ID}` — never `CLAUDE_PLUGIN_ROOT` (dEitY719/authoring-skills#32,
dEitY719/dotfiles#1829). Both checks are therefore **WARN-only** — a
Claude-Code-only skill must never FAIL for it — and read-only.

Scan set for both: `SKILL.md` plus every text file anywhere under the skill
directory, recursively (dEitY719/authoring-skills#87) — with the same pruned
directories (`tests/`, `__pycache__/`, `.git/`, `node_modules/`, virtualenvs)
and the same self-test/fixture exclusions (`*selftest*`, `*selfcheck*`,
`test_*`, `*_test.*`) as Check 15, so both checks agree on what the bundle is.

**Symlinks (Checks 11, 15, 17, 18).** A scan never follows a
symlink inside the skill (issue #32 keeps results deterministic),
but it never skips one silently either (dEitY719/authoring-skills#77, #98): every
symlinked dir a scan met and did not enter, and every symlink to a regular
file that the check's own file filter selects (`*.md` for Check 11,
`*.sh`/`*.py` for Check 15, any bundle file for Checks 17/18 — a link's
unread target cannot show whether it is text), is named in that check's note
(`symlink(s) not followed, unscanned: <path>`), and a PASS or N/A (Check 11's allowlisted N/A excepted)
becomes WARN — content an installer that follows links would ship went
unread. A dir link whose target lies inside a directory the same scan already
walks (`lib/current -> v2`) is not reported: that content was read under its
real path. A file link is likewise not reported when its target is itself a
file the scan read (`lib/alias.sh -> run.sh`); a target the filter passed over
(`lib/net.py -> ../data/net.txt`, a self-test name) was never read, so its link
is reported. So is a dir link whose target sits under a pruned directory
(`lib/fx -> ../tests/fx`, Checks 15, 17, 18): the scan never read it. The audited skill directory itself is still dereferenced (Check 15).

### Check 17: Bundle Self-containment
Extract every relative path token starting with `../` (after a `(`, backtick,
quote, `=` or whitespace — markdown link targets, quoted/backticked paths,
`source`/`.`/`bash`/`sh` arguments) that **names a file** (`name.ext`;
a `#anchor` is dropped). Normalise it as a string against the referencing
file's own directory — symlinks are never followed, so the result is the
same on every install. A path that climbs above the skill directory is a
violation. Two more forms are extracted the same way (dEitY719/authoring-skills#34):

- **Skill-dir variable** — `$SKILL_DIR/../…`, `$HERMES_SKILL_DIR/../…`,
  `$CLAUDE_SKILL_DIR/../…` (bare, braced, or `${X:-…}`). The variable is the
  skill directory, so the rest is normalised from the skill root. This is an
  executed path, not an example: it is checked **inside code fences too**.
- **Skill-root-relative `../` in `references/`** — many reference files write
  paths relative to the skill root, as `SKILL.md` does. A `../` path there is
  also a violation when the file-relative target **does not exist** and the
  skill-root-relative target escapes. The existence test only looks inside
  the skill directory, so it stays deterministic; an existing file-relative
  target (`../SKILL.md` from `references/a.md`) is never flagged.

| Result | Criteria |
|---|---|
| PASS | no path escapes the skill directory |
| WARN | one or more do — the note lists `file:line -> path` (first five, then `+N more`); OR a symlinked dir or file in the scan set went unscanned (see "Symlinks" above) |

Not violations: plain `../` paths inside a markdown code fence (``` / ~~~ —
illustrative examples), `http(s)://` URLs, and bare directory talk such as
`../..` or `../../.git` (no file named). A link to a repo-wide doc
(`../../../docs/…`) is not a runtime dependency but still breaks after a
single-skill install, so it WARNs the same.

**How to fix** (report's Next Actions):
- shared script → vendor it into the skill (`lib/vendor/`, the pattern already
  in use), with CI proving the copy has not drifted from its source;
- another skill's `references/` → move the needed part into this skill's own
  `references/`, or refer by name ("see `<plugin>:<skill>`, section X")
  instead of by path.

### Check 18: Plugin-root Fallback
Find every dollar-expansion of `CLAUDE_PLUGIN_ROOT` (braced or bare) that
would execute: inside a code fence, on a non-comment line of a script, or in
markdown prose only as a command (`` `bash "${CLAUDE_PLUGIN_ROOT}/…"` ``) — a
sentence that merely names the variable is not a use. A use is **protected**
when any of these holds:

- it is a default expansion, `${CLAUDE_PLUGIN_ROOT:-…}`;
- the same code block (fence; a script file is one block) carries a guard,
  `[ -n "${CLAUDE_PLUGIN_ROOT…` or `[ -z "${CLAUDE_PLUGIN_ROOT…` (braces,
  quotes and `[[` optional);
- the same file tells other harnesses what to do — it contains
  `other harness`, `다른 하네스`, `그 외 하네스`, `elsewhere export`,
  `export CLAUDE_PLUGIN_ROOT=` or `HERMES_SKILL_DIR`.

| Result | Criteria |
|---|---|
| PASS | every use is protected |
| WARN | one or more unprotected uses — the note lists `file:line`; OR a symlinked dir or file in the scan set went unscanned (see "Symlinks" above) |
| N/A | no executing use of `CLAUDE_PLUGIN_ROOT`, and no symlinked dir or file went unscanned |

Recommended pattern to quote in the report — tier 1 is Hermes' skill-relative
dir, tier 2 the guarded plugin root, else `[FAIL]` (canonical shape:
`dEitY719/harness-skills` `references/plugin-root.md`, tier-1 and Hermes rows):

```sh
_s=""
if [ -n "${HERMES_SKILL_DIR}" ]; then _s="${HERMES_SKILL_DIR}/lib/verify-html.sh"
elif [ -n "${CLAUDE_PLUGIN_ROOT:-}" ]; then _s="$CLAUDE_PLUGIN_ROOT/skills/<skill>/lib/verify-html.sh"
fi
[ -n "$_s" ] && [ -f "$_s" ] || { printf '[FAIL] plugin root unresolved (tried: %s) — export HERMES_SKILL_DIR=<this skill dir> or CLAUDE_PLUGIN_ROOT=<plugin dir>\n' "${_s:-nothing}" >&2; exit 1; }
```

Spell it exactly `${HERMES_SKILL_DIR}`: Hermes text-substitutes only that
token into `SKILL.md`, so `$HERMES_SKILL_DIR` or `${HERMES_SKILL_DIR:+…}` is
never replaced. It is the skill directory itself, so use it skill-relative —
never `${HERMES_SKILL_DIR}/../..`, which points above a single-skill install
(Check 17 WARNs on any file reached that way). The tier-1 arm needs the script vendored inside
the skill (Check 17).

Executable mirror for both: `skills/skill-check/lib/skill_check.sh` Checks
17–18, self-tested by `skills/skill-check/lib/selftest.sh`. Keep the rules
identical between that script and this section.

---

## Invocation Gate Check (20)

### Check 20: Invocation Gate
Mechanical, **WARN-only**. Claude Code lets a plugin skill be made user-only
only through its own frontmatter: `disable-model-invocation: true` (no
user/policy/flag setting reaches a single plugin skill). A skill intended only
for user invocation should carry it — and a **callee** must not, because the field stops the model
from invoking the skill, which breaks every pipeline that calls it.

A skill is a callee when either holds:

- another file in a searched tree names it in a call form —
  `Skill(<name>` or `Skill(<plugin>:<name>`, or `skill: "<name>"` /
  `skill: "<plugin>:<name>"` (the audited skill's own directory, `tests/`,
  `.git/`, `node_modules/`, `worktrees/` and `.worktrees/` are skipped). The
  audited repo is always searched. `SKILL_CHECK_CALLER_ROOT`, which batch `-R`
  runs set to the `-R` directory, adds the sibling repos directly under it;
  linked worktrees sharing the audited repo's Git common directory are skipped;
- its frontmatter declares `metadata.callee: true` — the opt-out marker for
  callers no search can see: a cron prompt, a repo outside the search root, or
  a prose "run `/<plugin>:<name>`" instruction (not a call form, not detected).

| Result | Criteria |
|---|---|
| PASS | not a callee and `disable-model-invocation: true` is set; OR a callee without the field (the note names the callers, or the marker) |
| WARN | no caller found and the field is missing → confirm whether the skill is intended to be user-only before adding it; retain model invocation for automatic skills, or use `metadata.callee: true` for unseen callers; OR a possible callee sets the field → check its callers; the note lists up to five caller files of the audited repo and only counts those in sibling repos (the note can reach an issue body) |

Caller detection is heuristic: examples, comments and documentation can match,
while dynamic calls and automatic model invocation can be missed. Inspect the
reported evidence and intended behavior before changing frontmatter.

**Name-only is deferred.** A name-only skill (listed by name, description kept
out of the model's context) has no frontmatter field in Claude Code yet
(checked against 2.1.335). This check does not invent one; add a name-only
criterion here once Claude Code ships the field. Until then, Check 16 bounds
the description's context cost.

Executable mirror: `skills/skill-check/lib/skill_check.sh` Check 20,
self-tested by `skills/skill-check/lib/selftest.sh`.
