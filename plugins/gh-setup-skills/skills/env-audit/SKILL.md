---
name: env-audit
description: >-
  Read-only audit of every GitHub Actions variable and secret a repo can see
  (org / repo / every environment), paginated to completion. Use for
  /gh-setup:env-audit, "이 repo 의 secrets/variables 전부 보여줘",
  "audit Actions env vars". Never a one-shot gh api lookup.
disable-model-invocation: true
allowed-tools: Bash, Read
license: MIT
compatibility:
  network: required
metadata:
  model_recommendation:
    tier: haiku
    reason: "deterministic collection lives in lib/env-audit.sh; the skill resolves the target and relays the report"
    claude: prefer
    non_claude: advisory-only
---

# gh-setup:env-audit -- Actions variables and secrets, all three tiers

Lists every Actions variable (with value) and secret (name and update time
only) that a repo can see: the org values shared with it, the repo's own, and
those of every environment. All real work lives in `lib/env-audit.sh`: the
pagination loop, the `total_count` cross-check, access classification, and
the two report files. Read-only: every call is a `GET` with `--hostname`.

## Help

If arg #1 is `-h`, `--help`, or `help`, read `references/help.md` and
output its content verbatim, then stop. No API calls.

## Step 1: Resolve the target

Locate `SKILL_DIR` (this file's directory). Pass the user's arguments
through unchanged:

- No repo given ("this project", "here"): pass none. The script parses
  `owner/repo` and the host from the cwd's `origin` remote and stops if
  there is none. Never guess a repo.
- A repo on another server than `origin` (GHES vs github.com): pass
  `--host <host>` explicitly.
- `--out-dir <dir>` only when the user names a directory (default `/tmp`).

## Step 2: Run

```
bash "${SKILL_DIR}/lib/env-audit.sh" [owner/repo] [--host HOST] [--out-dir DIR]
```

Exit codes (full table in `references/help.md`):

- `0` complete.
- `2` report produced but incomplete (a `WARN:` total mismatch, an org
  403, or the repo tier / an environment not accessible). Relay the report
  and say it is incomplete.
- `1` fatal, no report. Quote the `error:` line and stop.

## Step 3: Relay

Always relay, verbatim:

1. The whole `## 1. Summary` section: the tier table, the org-tier note,
   the conflict list, any `Incomplete` block, and the two file paths.
2. Every `WARN:` line from stderr.
3. The detail sections the user asked about (a tier, a name, all of it).
   When they asked only "is X set?", answer from the tables and name the
   tier it lives in.

A tier marked `no access` or `not found` was not collected. Never report it
as empty and never conclude a value "does not exist" there.

The variables file holds values (mode 600). Do not paste values the user did
not ask for into the conversation.

## Constraints

- Never re-implement this with a one-shot `gh api .../variables` or
  `.../secrets` lookup to "check quickly". A single call returns only the
  first page (30 rows on a GHES, whatever `per_page` says) and silently
  drops the rest. That failure is why this skill exists.
- Never mutate anything: no `-X`, `-f`, or `--method` on any call.
- Wrap the script, do not rewrite it, and never swallow a `WARN:` line to
  keep an exit code clean. From non-Claude contexts run
  `bash skills/env-audit/lib/env-audit.sh` directly.
