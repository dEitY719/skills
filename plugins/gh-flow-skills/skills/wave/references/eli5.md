# gh-flow:wave — Picture comment per PR (eli5, dEitY719/skills#14)

The single source for the eli5 step. Every PR `wave` carries gets one
`visuals:eli5-comment` picture comment, on by default and switched off only by
`--no-eli5`. The picture is committed into the PR itself
(`docs/pr-assets/pr<PR>-card.png`), and after the merge the comment's picture
URLs are re-pinned to the merge commit, so deleting the PR branch and worktree
never breaks them. No separate docs PR, no extra descendant.

## D1. Who and when

The worker, never the coordinator: the coordinator runs no git in a worktree
(NF-1) and only the worker knows the final diff. The shared brief
(`gh-flow:waves`'s `references/worker-brief.md`) has one slot, `<ELI5_STEP>`,
between steps 4 and 5. Existing step numbers are pinned by
`tests/waves-contract.sh`, so the new steps are `4b` and `5b`, not a renumber:

- **4b (before merge)** — after step 4's rebase, so the picture describes the
  final code (after review fixes and CI), not an earlier PR body.
- **5b (after merge)** — right after step 5 proves `MERGED <oid>`.

`gh-flow:waves` fills the slot with `none` (the slot line is deleted), so its
workers behave exactly as before.

## Slot fills

`<eli5-dir>` is the `visuals:eli5-comment` skill directory the prerequisite
check (D5) resolved; the coordinator writes it into the brief literally, and
fills `<host>`, `<remote>`, `<base>` and `<owner/repo>` exactly as it fills
them in the rest of the brief. `<PR>`, `<oid>` and `<out>` stay for the worker:
the PR number, the merge commit, and a scratch directory of its own.

The worker never calls `Skill(visuals:eli5-comment, ...)`: that skill sets
`disable-model-invocation: true` (a public post must not start from a model's
guess), so the call is refused. The worker reads its `SKILL.md` and follows
it instead, with the wave run as the explicit request.

- default — the slot takes this text verbatim:

  ```
  4b. Picture comment (gh-flow:wave's references/eli5.md). Skip to step 5 if the
     PR already has the card comment (one that starts with <!-- eli5-comment:card -->
     after leading whitespace; a review that only quotes the marker is not it), its pinned <sha> is
     an ancestor of HEAD and git diff --quiet <sha> HEAD -- . ':!docs/pr-assets'
     (nothing but the picture changed since; resume). Otherwise read
     <eli5-dir>/SKILL.md and follow its steps 1-5 for PR <PR> as an explicit
     "올려 줘" request (no confirmation; do not call it via Skill(), it is not
     model-invocable), with these rules: ground every
     claim in git diff <remote>/<base>...HEAD and tests you ran in this
     session (a PR-body number only with its source); start no app, so no
     compare/image/markers sheets, only before/after/flow/tiles/unverified, and
     a PR that changes a screen gets 화면 미촬영 in unverified; publish with
     GH_HOST=<host> ELI5_REMOTE=<remote> bash <eli5-dir>/scripts/publish_assets.sh --in-repo docs/pr-assets <out>/pr<PR>-card.png
     (never a pr-assets/* branch), key card, post only through
     GH_HOST=<host> python3 <eli5-dir>/scripts/comment.py --repo <owner/repo>, never gh pr comment; keep scratch output in
     your scratchpad and rm only as a standalone one-line command; open the PNG
     yourself (visual_check: done, or skipped if you cannot read images). Then
     run GH_HOST=<host> gh pr checks <PR> --watch -R <owner/repo> once more. On failure retry 4b once; still
     failing -> do not merge, report [FAIL] eli5 — <reason>.
  5b. Right after step 5 prints MERGED <oid>:
     GH_HOST=<host> python3 <eli5-dir>/scripts/comment.py --number <PR> --key card --repin <oid> --post --repo <owner/repo>
     It rewrites only the SHA of each pinned URL and stops if the path is
     missing at <oid>. A failure here does not undo the merge: report
     [OK] merged with eli5: [WARN] repin failed.
  Add the final-report lines eli5: [OK] <comment url> pinned <oid7> | [WARN] repin failed | [FAIL] <reason>
  and visual_check: done | skipped.
  ```

- `--no-merge` — the same 4b; 5b reads `5b. No merge, so no repin: report
  eli5: [OK] <comment url> pinned <head7> and put "repin pending" in blocked:
  with the exact command GH_HOST=<host> python3 <eli5-dir>/scripts/comment.py --repo <owner/repo> --number <PR> --key card --repin <mergeCommit> --post.`
  The comment stays pinned to the PR head, which a later rebase merge does not
  keep on base — the report says so instead of hiding it.
- `--no-eli5` — `4b. No picture comment (--no-eli5). Report eli5: [SKIP] --no-eli5.`
- `gh-flow:waves` — `none`: delete the slot line.

## D2. 4b detail

The evidence is `git diff <remote>/<base>...HEAD` plus test output from this
run. The picture lives in the PR branch: `publish_assets.sh --in-repo`
commits only that path, pushes the PR branch (pre-push hooks run) and prints a
URL pinned to the pushed head. `pr<PR>-card.png` is unique per PR, so no
rebase conflicts. Posting is unattended: the `올려 줘` argument is
eli5-comment's own confirm-skip (its `references/help.md`); the wave run is the
approval. The picture push can wake a reviewer bot again; that is accepted, and
the picture is pushed once, before the merge. Where branch protection dismisses
stale approvals on a new push, `gh-pr:merge` then refuses: the worker reports
`[FAIL] not merged` and the PR waits for a human, as for any other refusal.

## D3. 5b detail

`gh-pr:merge` rebases by default, so the PR head commit is not on base and the
4b URL stops resolving once the branch is gone. `comment.py --repin <oid>`
reads the same `--key card` comment, swaps only the SHA of each
`blob/<sha>/...` URL, checks each path exists at `<oid>` first, and edits that
comment — the model never rewrites the body.

## D4. Coordinator check (NF-3: never trust the report)

Right after the `mergeCommit.oid` check, unless `--no-eli5` or `--no-merge`:

```
GH_HOST="$TARGET_HOST" gh api --paginate "repos/$TARGET_REPO/issues/<PR>/comments" \
  --jq '.[] | select((.body // "") | sub("^\\s+"; "") | startswith("<!-- eli5-comment:card -->")) | .body'
```

- Exactly one comment starts with the marker (after leading whitespace). A
  comment that only quotes it mid-body, such as a review, is not the card and
  does not count (skills#17).
- Every picture URL in it is `blob/<sha>/docs/pr-assets/...`, and `<sha>` is
  on base: `git -C "$MAIN" fetch <remote> <base>`, then
  `git -C "$MAIN" merge-base --is-ancestor <sha> <remote>/<base>`.

Either failing makes that issue's `eli5` column `[WARN]`. For a worker's
`[WARN] repin failed` the coordinator retries the 5b command once itself; still
failing, `Next:` carries the exact command.

## D5. Flags and prerequisite check

- `--no-eli5` — the `--no-eli5` fill above; report `[SKIP] --no-eli5`; no
  prerequisite check.
- `--no-merge` — 4b only; `Next:` names `repin pending`.
- Before the first spawn the coordinator checks once. Any miss stops the run
  before a worktree exists:
  `gh-flow:wave stopped — eli5 prerequisites missing (<what>)`, with `Next:`
  naming `--no-eli5` or how to install the missing piece. Feature detection,
  never a version compare:

```sh
[ -n "${CLAUDE_PLUGIN_ROOT:-}" ] || case "<skill-base-dir>" in /*) CLAUDE_PLUGIN_ROOT=$(cd -P -- "<skill-base-dir>/../.." 2>/dev/null && pwd) ;; esac  # tier 2, agent-filled (#41)
d=${ELI5_COMMENT_DIR:-}
if [ -z "$d" ] && [ -n "${CLAUDE_PLUGIN_ROOT:-}" ]; then  # sibling plugin in the same cache: <cache>/<marketplace>/visuals/<version>/
    d=$(for c in "$CLAUDE_PLUGIN_ROOT"/../../../*/visuals/*/skills/eli5-comment; do [ -f "$c/scripts/comment.py" ] && printf '%s\n' "$c"; done | sort -V | tail -n 1)
fi
miss=''
[ -n "$d" ] && [ -f "$d/scripts/comment.py" ] || miss="$miss visuals:eli5-comment skill (set ELI5_COMMENT_DIR);"
[ -z "$d" ] || python3 "$d/scripts/comment.py" --help 2>/dev/null | grep -q -- '--repin' || miss="$miss comment.py --repin;"
[ -z "$d" ] || grep -q -- '--in-repo' "$d/scripts/publish_assets.sh" 2>/dev/null || miss="$miss publish_assets.sh --in-repo;"
node -e 'process.exit(+process.versions.node.split(".")[0] < 18 ? 1 : 0)' 2>/dev/null || miss="$miss Node 18+;"
{ [ -n "${ELI5_PLAYWRIGHT_DIR:-}" ] || command -v npm >/dev/null; } || miss="$miss playwright (or npm to install it in a temp dir);"
[ -z "$miss" ] && printf 'eli5-dir %s\n' "$d" || printf 'gh-flow:wave stopped — eli5 prerequisites missing (%s)\n' "$miss"
```

The loop keeps the highest version by `sort -V` (`1.10.0` after `1.9.0`); set `ELI5_COMMENT_DIR` to pin one. Playwright is found by
eli5-comment's own rules (`ELI5_PLAYWRIGHT_DIR`, `ELI5_CHROME`); when only npm
is present the worker installs it into a temp dir, never into the target repo.
The dependency on the `visuals` plugin is documented only (README, CLAUDE.md);
no manifest declares it.

## D6. Unattended rules

- The wave run is the posting approval; the brief passes `올려 줘`.
- Workers start no app (existing brief rule), so no screenshot sheets; this
  also keeps private screens out of a public repo.
- Scratch output in the scratchpad; `rm` only as a standalone one-line command.
- Comments only through `comment.py`, never `gh pr comment`.

## D7. visuals-skills side

`publish_assets.sh --in-repo <dir> <png...>` and `comment.py --repin <sha>`,
documented in eli5-comment's `references/publish.md` and `references/help.md`,
tested offline by its `tests/run-tests.sh`. The visuals change merges first.

## D8. Failure meaning

- 4b failing (render, push or post), once retried: the worker reports
  `[FAIL] eli5 — <reason>` and does not merge. That follows the ordinary
  failure propagation (`references/constraints.md`): a `[FAIL]` comment on the
  issue, descendants deferred in `blocked.md`'s three-part form, siblings go on.
  The way out is `--no-eli5`.
- 5b failing is `[WARN]` (D3, D4), never a `[FAIL]`: the merge already happened.

## D9. Report

- Worker final report: `eli5: [OK] <comment url> pinned <oid7> | [WARN] repin failed | [SKIP] --no-eli5 | [FAIL] <reason>`
  and `visual_check: done | skipped`.
- `references/report-template.md`: an `eli5` line per issue and an `eli5`
  column in the final table.
