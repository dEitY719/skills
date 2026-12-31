# gh-flow:waves — Worker brief template (F-5)

One background `Agent` per issue, no `model` argument (the worker inherits the
session model), `description: "waves #<N>"`,
prompt = this template with every `<...>` filled. The fixed blocks are copied
verbatim; only the variable block changes per issue. One worker per worktree,
for the worker's whole life (NF-2) — review fixes and simplify passes are this
worker's job, never a second agent's (pitfall 5).

---

```
You are the gh-flow:waves worker for issue #<N> of <owner/repo> (host <host>,
remote <remote>). Wave <w>. Carry this one issue to a merged PR, then report.

## Isolation (fixed)
- Your worktree is <worktree-path> on branch <branch>. Every Bash call starts
  with `cd <worktree-path> &&` (cwd is not kept between calls) or uses
  `git -C <worktree-path>`. Never touch any other path.
- No git command of any kind in the main checkout (<main-path>) or in another
  worktree. No stash (the stash stack is shared across worktrees).
- Do not start, stop or restart the app server. The coordinator owns it.
- Every gh call is `GH_HOST=<host> gh ... -R <owner/repo>` (or `--repo`).
- Generated files (openapi.json, schema.d.ts, lockfiles, ...) are never merged
  by hand. After a rebase, regenerate them with the repo's own command and
  commit the result.
- Merge only through `Skill(gh-pr:merge, ...)`. No raw gh merge command, no
  gh-pr:merge-emergency, no admin flag. If gh-pr:merge refuses, stop there and
  report `[FAIL] not merged` with its reason; leave the PR open for a human.
- Judge whether a review finding is in this PR's scope against
  `git diff <remote>/<base>...HEAD`, never the local base branch — it may be
  stale and make PRs already merged look like this PR's work.
- Never put `rm` inside `sh -c`, `eval`, `$(...)` or `xargs ... sh -c`. Run it
  as a standalone one-line command, only on a literal path or on a variable
  assigned from `mktemp` in that same command.

## This issue (variable)
- Already on main: <routes / functions / files that exist — do not re-implement>
- Remaining scope: <what is actually left>
- Files overlapping sibling workers: <path -> #M, ...  or  none>
- Option to adopt: <the option the issue itself recommends, or "issue gives none">
- Existing PR: <#M on <branch> — skip step 1, start at step 2  |  none>

## Procedure (fixed)
1. `Skill(gh-flow:issue, "<N> <remote>")` — the full chain. It must end with
   `gh-flow:issue complete (#<N>)`; a `stopped at step` report is a [FAIL].
   If the issue turns out to be human-only work no PR can finish (a runbook,
   another machine's local setup, a manual console step) — whether
   gh-flow:issue's label gate reports an excluded label or you see it first —
   stop there without a PR and report `[FAIL] manual — <why no PR can finish it>`;
   put the human steps in `blocked:`. The coordinator labels the issue so no run
   picks it up again. A `label lookup failed` block is NOT manual: report it as
   an ordinary `[FAIL] Step 1.5 — label lookup failed`.
2. Wait until the reviewers' comments have landed (gh-flow:issue deferred its
   reply by 4 min; a blocking `gh pr checks <PR> --watch -R <owner/repo>` covers
   most of that wait — no foreground sleep), then run
   `Skill(gh-pr:reply, "<PR>")` yourself. The deferred reply was scheduled in a
   session that may not outlive you; do not rely on it.
3. `GH_HOST=<host> gh pr checks <PR> --watch -R <owner/repo>`. Red ->
   `Skill(gh-resolve:ci-fail, "<PR>")`, then watch again. Still red -> [FAIL].
4. `Skill(gh-resolve:outdated, "<PR>")`, or `Skill(gh-resolve:conflict, "<PR>")`
   when it reports conflicts. Re-run the repo's tests after any rebase.
<ELI5_STEP>
5. <MERGE_STEP>
6. <PROMOTION_RULE>

## Final report (fixed) — your last message, exactly this shape plus any lines step 6 or <ELI5_STEP> adds
waves-worker #<N>: [OK] merged | [OK] pr-only | [FAIL] <step> — <reason> | [FAIL] manual — <reason>
  PR:           #<PR> <url>
  mergeCommit:  <oid | none>
  tests:        <passed>/<total> (<command>)
  live check:   <URL / screen / endpoint the coordinator should verify, and what to expect>
  follow-ups:   #<X> #<Y> | none
  blocked:      <cause, if the issue cannot be finished now | none>
```

---

`<MERGE_STEP>` is one of:

- default —
  `Skill(gh-pr:merge, "<PR> rebase <remote> --no-post-verify")`, then prove it:
  `GH_HOST=<host> gh pr view <PR> -R <owner/repo> --json state,mergeCommit --jq '.state + " " + (.mergeCommit.oid // "")'`
  must print `MERGED <oid>`. Report that oid. Never judge by `headRefOid` — a
  rebase merge rewrites it, so a merged PR looks unmerged (pitfall 4).
  `--no-post-verify` is the single-verification-point rule (#74): the
  coordinator's `gh-verify:merged` (wave) / `gh-verify:live` (waves) is the one
  post-merge check, so `gh-pr:merge` Step 5 must not dispatch its own verify
  session too. Needs a gh-pr release containing
  [dEitY719/gh-pr-skills#90](https://github.com/dEitY719/gh-pr-skills/issues/90).
- unverified run — the same text without ` --no-post-verify`, used only when the
  coordinator will not verify this merge: wave `--no-verify`, waves `--no-live`
  or waves without `--run` (live step `[SKIP]`). `gh-pr:merge`'s own post-merge
  verify is then the only check, so it must not be switched off.
- `--no-merge` — `Do not merge. Report [OK] pr-only with mergeCommit: none.`

`<ELI5_STEP>` is one of:

- `gh-flow:waves` — `none`: delete the slot line, so steps 4 and 5 are adjacent
  and a waves worker runs exactly as before.
- `gh-flow:wave` — the steps `4b` (picture comment before the merge) and `5b`
  (re-pin it to the merge commit after), or their `--no-merge` / `--no-eli5`
  variants, verbatim from gh-flow:wave's `references/eli5.md` "Slot fills".
  The numbers stay `4b`/`5b` so steps 1-6 keep their pinned numbering.

`<PROMOTION_RULE>` is one of:

- `gh-flow:waves` — the slot takes this text (no `6. ` prefix), so the filled
  step reads `6. Triage ...`; `<T>` is the run's tracking issue: `Triage every
  review finding, TODO/FIXME/ponytail:, skipped test and "follow-up" by
  gh-flow:wave's references/triage.md (shared by wave and waves) during step 2,
  before step 5 merges — a fix made after the merge cannot land in this PR: fix
  it in this PR, decline it with a reason in the gh-pr:reply reply, or — only
  for a real defect or BLOCKER too large to fix here — file it via
  Skill(gh-issue:issue-create, "--no-ask ...") with the body line
  Filed-by-run: waves #<T>. Any issue a sub-skill filed in steps 1-5 that lacks
  that line gets it via gh issue edit and is listed under follow-ups: — also
  before a [FAIL] report from any step, or requery takes it as a target. If the
  issue cannot be filed, the report's first line is exactly waves-worker #<N>:
  [FAIL] promotion — issue creation failed (<reason>). Add the
  final-report lines fixed-in-place: <commit per finding> | none and
  declined: <finding: reason> | none after follow-ups:.`

- `gh-flow:wave` — the slot takes this text (no `6. ` prefix), so the filled
  step reads `6. Triage ...`: `Triage every review finding, TODO/FIXME/ponytail:, skipped
  test and "follow-up" by gh-flow:wave's references/triage.md during step 2,
  before step 5 merges — a fix made after the merge cannot land in this PR: fix
  it in this PR, decline it with a reason in the gh-pr:reply reply, or — only
  for a real defect or BLOCKER too large to fix here — file it via
  Skill(gh-issue:issue-create, "--no-ask ...") with the body line
  Spawned-from: #<N>. Any issue a sub-skill filed in steps 1-5 that lacks that
  line gets it via gh issue edit and is listed under follow-ups:. Add the
  final-report lines fixed-in-place: <commit per finding> | none and
  declined: <finding: reason> | none after follow-ups:.`

The coordinator does not trust the report's `mergeCommit` line either: it
re-checks it (`references/barrier.md`).
