---
name: issue-create
description: >-
  Save the current conversation as a GitHub issue, classified by
  conventional-commit prefix. Use for /gh-issue:issue-create,
  "이 대화 이슈로 등록", "기록용 이슈 만들어". A pre-decision RFC goes to
  gh-issue:discussion-create instead. Flags: references/help.md.
license: MIT
allowed-tools: Bash, Read, Grep
compatibility:
  network: required
metadata:
  model_recommendation:
    tier: sonnet
    reason: "chat→issue summarization with classification + auto-labels + clarification guard"
    claude: prefer
    non_claude: advisory-only
---

# gh-issue:issue-create — Conversation → GitHub Issue

Convert the current chat into a well-structured issue on the target repo (본문은 대화 언어로), execute immediately, and print only the issue number + URL.

## Help

If arg #1 is `-h`, `--help`, or `help`, read `references/help.md` and output its content verbatim, then stop. No API calls.

## Options

All arguments, flags, and env vars are in `references/options.md` (Option | Description
| Default). Key: `[remote]` positional (default `origin`), `--no-auto-labels`,
`--no-auto-deps`, `--auto-label-debug`, `--label`, `--assignee @me`, `--no-ask`,
`--as-discussion <category>`, `GH_DISABLE_AI_METRICS=1`.

## Step 1: Detect Repo Context

Record `START_TS=$(date +%s)` for Step 3.5. Parse the positional remote arg + flags. Confirm a git repo (`git rev-parse --show-toplevel`) and resolve **both** `TARGET_REPO=<owner>/<repo>` and `TARGET_HOST` from that remote's URL, then `export GH_HOST="$TARGET_HOST"` (substeps in `references/repo-resolution.md`). Never silently fall back to `origin` when the user-supplied remote is missing. 이후 모든 `gh` 호출은 host 와 repo 를 둘 다 명시한다 — 형태와 근거는 같은 파일의 "Host targeting rule". When `--as-discussion <category>` is present, follow `references/discussion-mode.md` to bind `DISCUSSION_MODE` / `CATEGORY` and validate the category (exit 3 on mismatch).

## Step 2: Classify the Conversation

Read `references/prefix-table.md` and pick exactly one conventional-commit prefix as dominant intent (covers disambiguation, `misc` default, large-`feat` heuristic, title formatting). `verify` = 라이브 검증 추적용 (산출물 issue+코멘트 누적); 테스트 코드 파일이면 `test` (`references/templates/verify.md`).

## Step 2.1: Clarification & Scope Guard

Apply `references/clarification.md` trigger signals (동사 없는 명사 나열 / 컴포넌트 ≥3
혼재 / feature 범위 미정의). 매치되면 1~2줄 확인 또는 분리안을 보내고 응답 전 `gh issue create` 호출 금지. "한 이슈로" 답하면 그대로 생성.

## Step 2.5: Auto-labels + Milestone (opt-in via SSOT)

Skip entirely when `--no-auto-labels` **or** `DISCUSSION_MODE=1` is set (dEitY719/dotfiles#619 F-3). Otherwise read `references/auto-labels.md` and follow verbatim (Stage-1 signal → SSOT load → label union → `GH_HOST`-pinned `gh label list` validation → milestone resolution). Stash kept labels + milestone for Step 4. `--auto-label-debug` emits the Stage-1 trace.

## Step 2.6: Dependency Auto-detect

Skip entirely when `--no-auto-deps` **or** `DISCUSSION_MODE=1` is set (dEitY719/dotfiles#1424 F-3). Otherwise scan the conversation for the F-1 선행-이슈 trigger phrases per `references/dependency-detect.md` — `#N 참고` 류 단순 언급은 제외(오탐 방지), `owner/repo#N` 은 v1 범위 밖이라 경고 후 스킵(NF-2). Stash the surviving numbers as `DEP_NUMS` for Step 4.5; detection touches no GitHub state (its only outputs are `DEP_NUMS` + the NF-2 stderr line), so it is safe before the issue exists.

## Step 3: Draft the Issue Body

Use the `references/templates/<prefix>.md` skeleton; title format per
`references/prefix-table.md`. 대상 저장소 계약 감지(`docs/.ssot/issue-stage-contract.md` 유무) 후 계약 저장소면 `Scope`·`Budget`·`AC 확정 기록 (Ready)` 을 골격에 merge — 감지·섹션·축약 규칙(사소한 수정은 Objective·AC-1·`AC 확정 기록`만, `AC 확정 기록`은 생략 불가): `references/issue-stage-contract.md`. **Over-compress 금지** — 파일 경로·명령 출력·결정·근거 유지
(200줄 이슈도 정상). `DISCUSSION_MODE=1` 일 때는 Acceptance Criteria 대신 Open Questions
섹션 + [[gh-issue:discussion-create]] 의 `references/rfc-template.md` 스켈레톤 사용 (압축 금지 동일).

## Step 3.1: 미결 게이트 (Open-Questions Gate)

Apply `references/clarification.md` → "미결 게이트 (Step 3.1)". 초안에 미결이 남아 있으면 결정으로 전환하기 전까지 `gh issue create` 를 호출하지 않는다 — 이 저장소의 이슈는 `gh-flow:issue` / `gh-flow:autopilot` / `gh-issue:proceed` 의 무인 실행 입력이라, 미결이 남으면 그 지점에서 체인이 멈추거나 근거 없이 추측해 진행한다 (dEitY719/dotfiles#1446). 확정 결과는 본문 `## 확정 사항 (Decisions)` 에 결정+근거로 남긴다. `--no-ask` 는 묻는 대신 보수적 자율 결정 후 `(자율 판단)` 표기, `DISCUSSION_MODE=1` 은 게이트 전체 스킵 (RFC 는 미결이 본질). 미결이 없으면 no-op — 아무 출력도 내지 않는다.

## Step 3.2: Ground-Truth Check
Unless `DISCUSSION_MODE=1`, apply `references/ground-truth.md` to the draft before creation; unresolved contradictions block `gh issue create`.
## Step 3.5: Compute AI Metrics

Read `references/metrics-baseline.md` and bind `TOKENS`, `HUMAN_H`, `ELAPSED` for Step 4
(inputs: `START_TS`, the prefix, drafted title+body; for `feat` infer small/medium/large from scope).
Also bind `HARNESS` / `LLM_MODEL` — your own harness and model, lowercase, `none` when unsure (추측 금지).

## Step 4: Create the Issue (or Discussion)

Write the body to a `mktemp` file `$BODY` and append the ai-metrics footer, then execute
`bash "$PLUGIN_ROOT/lib/create-issue.sh" --title "<title>" --body-file "$BODY" "${LABEL_ARGS[@]}" "${MILESTONE_ARGS[@]}"`
(`$PLUGIN_ROOT`: proven by Step 1's `resolve-target.sh`); `DISCUSSION_MODE=1` runs `lib/create-discussion.sh`
instead. Dispatch + contracts: `references/discussion-dispatch.md`, `references/create-cmd.md`. 확인 질문 없이 즉시 실행.

## Step 4.5: Link Dependencies

When `DEP_NUMS` is non-empty, `DEP_WARNINGS=$(bash "$PLUGIN_ROOT/lib/link-deps.sh" "$NEW_NUM" $DEP_NUMS)` (`NEW_NUM` = Step 4 URL's last segment; contract in `references/dependency-detect.md`) — the new issue number only exists after Step 4, which is why the link waits until here. Non-fatal (NF-1): always exit 0; each failure is one `[WARN]` line for `references/report-template.md`.

## Step 5: Report

Output format (Issue / Discussion / failure) is in `references/report-template.md`. Always
end with an `[OK]`/`[FAIL]` verdict line + a `Next:` hint.

## Constraints

See `references/constraints.md` (assignee/label rules, always `GH_HOST="$TARGET_HOST"` +
`--repo "$TARGET_REPO"`, fail-fast on missing remote, no over-compression, dependency
auto-link is non-fatal, `--as-discussion` explicit-intent only, no confirmation prompts).

## Related Skills

`gh-issue:discussion-create` — same conversation capture, pre-decision RFC lifecycle;
reachable from here via `--as-discussion <category>` (dEitY719/dotfiles#619).
