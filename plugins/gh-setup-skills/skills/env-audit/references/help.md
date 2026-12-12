# gh-setup:env-audit -- help

Read-only audit of every GitHub Actions variable and secret a repo can see,
across three tiers, paginated to completion.

## Usage

```
/gh-setup:env-audit [owner/repo] [--host HOST] [--out-dir DIR]
bash skills/env-audit/lib/env-audit.sh [owner/repo] [--host HOST] [--out-dir DIR]
bash skills/env-audit/lib/env-audit.sh --self-test | -h | --help
```

## Flags

| Flag | Default | Meaning |
|------|---------|---------|
| `owner/repo` | from `origin` | Target repo. Without it, parsed from the cwd's `origin` remote (https, `ssh://`, and `git@host:owner/repo` forms). No remote and no argument stops the run. |
| `--host HOST` | `origin`'s host, else `github.com` | API host. Carried as `--hostname` on every `gh api` call, so a machine logged in to both a GHES and github.com never queries the wrong server. |
| `--out-dir DIR` | `/tmp` | Existing directory for the two report files. A missing directory stops the run. |
| `--self-test` | | Offline regression suite with a fake `gh` on `PATH`. No network. |
| `-h`, `--help` | | Usage. |

## Endpoints (all GET)

| Tier | Variables | Secrets |
|------|-----------|---------|
| org | `repos/{owner}/{repo}/actions/organization-variables` | `repos/{owner}/{repo}/actions/organization-secrets` |
| repo | `repos/{owner}/{repo}/actions/variables` | `repos/{owner}/{repo}/actions/secrets` |
| environment | `repositories/{repo_id}/environments/{env}/variables` | `repositories/{repo_id}/environments/{env}/secrets` |

- The org tier uses the repo-scoped endpoints: they list the org values
  actually shared with this repo and need only repo access. `orgs/{org}/...`
  would list the whole org and need org admin.
- Environments are discovered from `repos/{owner}/{repo}/environments` (also
  paginated). `{env}` is URL-encoded; `{repo_id}` comes from
  `repos/{owner}/{repo}`. This form, without an `actions/` segment, works on
  github.com and GHES.

## Pagination

Every list endpoint, environment discovery included, is read the same way:

- request `per_page=100` and loop `page=1,2,...` until a page comes back
  empty. A GHES caps pages at 30 rows whatever `per_page` says, and `page=K`
  is the server's page at that size, so a short page is not the last page;
- drop the `total_count` line from every page;
- compare the collected rows with `total_count`; a mismatch prints
  `WARN: <endpoint> collected N rows but total_count=M`;
- stop with an error after 200 pages rather than return a partial list.

## Access status

| Status | Meaning |
|--------|---------|
| `ok` | Collected in full. |
| `no access (HTTP 403)` | The token cannot read this tier. |
| `not found (HTTP 404\|422)` | Org tier: the owner is not an organization or is not visible to this token (a user-owned repo answers 422). Elsewhere: missing. |
| `error (HTTP N)` | Any other failure on page 1. |

A tier that is not `ok` shows `-` counts and a `Not collected` line. It
is never shown as an empty list.

## Output

1. stdout, markdown. Section 1 is the summary: one row per tier
   (`Tier | Access | Variables | Secrets`), the org-tier note, conflicts, any
   `WARN` lines, and the two file paths. Sections 2+ hold one tier each:
   variables (`Name | Value | Updated`) and secrets (`Name | Updated`).
2. `<out-dir>/<owner>-<repo>-gh-env-variables.md`: variables with values,
   every tier.
3. `<out-dir>/<owner>-<repo>-gh-env-secrets.md`: secret names and update
   times, every tier. Secret values are never readable through the API.

Both files are overwritten on every run and written mode 600 (umask 077),
because the variables file holds values.

## Conflicts

A name present in both variables and secrets of the same scope (org, repo,
or one environment) is listed under Conflicts: a pipeline that merges both
into one env file fails on the duplicate. Collisions across tiers (an org
variable and a repo variable of the same name) are a non-goal and are not
reported; precedence is environment > repo > org, but the report shows the
tiers side by side and does not resolve them.

## Exit codes

| Code | When |
|------|------|
| `0` | Complete. Every tier collected, or the org tier legitimately 404/422 (owner not an organization). No `WARN`. |
| `2` | Report produced but incomplete: any `total_count` mismatch, or the org tier answered 403/other, or the repo tier, environment discovery, or an environment's page 1 answered 403/404/other (recorded as that tier's access status; the run continues). |
| `1` | Fatal, no report and no files: usage error, repo not `owner/repo`, no `origin` and no repo argument, missing `--out-dir`, `gh` not installed or not authenticated for the host (`gh auth status --hostname`), the repo id unreadable, any HTTP failure on page 2 or later, or the 200-page cap. |

## Non-goals

- Creating, changing, or deleting anything. Every call is a GET.
- Reading secret values. The API never returns them.
- Deciding which tier wins for a name, or diagnosing org membership.
