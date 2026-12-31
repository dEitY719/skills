---
name: autopilot
description: >-
  [Claude Code] 완성된 spec 하나로 Stage-B(계획→이슈→구현→PR→리뷰답변)를 사용자
  승인 없이 끝까지 자율 실행한다 — 머지는 하지 않는다(사람 몫). Use for
  /gh-flow:autopilot, "spec 부터 PR까지 자동으로", "stage-B 자동 실행",
  "autopilot 돌려", "내 승인 없이 끝까지 완수해". Stage-A(spec 작성)는 대상 아님.
disable-model-invocation: true
license: MIT
allowed-tools: Bash, Read, Edit, Write, Grep, Skill, Agent, TaskCreate, TaskUpdate, TaskList
metadata:
  model_recommendation:
    tier: opus
    reason: "autonomous multi-stage orchestration + Advisor 검증 판단(계획 품질·inline/SDD·테스트 검증); worker 위임(model 미지정)"
    claude: prefer
    non_claude: advisory-only
---

# gh-flow:autopilot — Stage-B 자율 실행 (spec → PR)

## Role

**승인된 spec 이 이미 있다는 전제**에서 Stage-B(구현계획 → 신규 이슈 → 구현 → PR → `/simplify`
→ `/gh-pr:reply`)를 사용자 승인·체크인 없이 끝까지 자율 실행하는 composition 스킬.
**Stage-A(brainstorming · spec 작성)는 대상이 아니다** — spec 이 준비된 뒤에 부른다.
**PR 머지도 하지 않는다 — 리뷰와 머지는 사람 몫이다.**

## CRITICAL CONTRACT — read before editing

**Recurring failure mode: early-stop between chained steps.** 세 가드 중 하나도
제거 금지 — (1) 체이닝된 `Skill()` 호출(Step 0a·0b·2·3·4·5) 사이 **대화 텍스트 0**,
(2) 하위 스킬 호출에 `--no-next-hint` 계열 옵션 사용, (3) 하네스 Stop hook
(`claude/hooks/devx_autopilot_stop_guard.py`, 완료 마커 `[step:gh-flow-autopilot/<id>] OK`
추적). 전체 근거는 `references/critical-contract.md`.

## Help

arg #1 이 `-h`/`--help`/`help` 이면 `references/help.md` 를 verbatim 출력 후 정지.
No API calls.

## Step 1 이전: Parse Args & Preconditions

인자 표: `references/help.md`.

`START_TS=$(date +%s)` 를 즉시 기록(리포트 elapsed 용). Preconditions(실패 시 즉시 정지) — 브랜치·spec
은 스크립트가 판정한다(exit 2 = 마지막 줄 `[FAIL] ...` 그대로 보고 후 정지, 출력 `spec=` 을 이후 spec 으로 사용):

```bash
[ -n "${CLAUDE_PLUGIN_ROOT:-}" ] || case "<skill-base-dir>" in /*) CLAUDE_PLUGIN_ROOT=$(cd -P -- "<skill-base-dir>/../.." 2>/dev/null && pwd) ;; esac  # tier 2, agent-filled (#41)
if [ -n "${CLAUDE_PLUGIN_ROOT:-}" ] && [ -f "$CLAUDE_PLUGIN_ROOT/skills/autopilot/lib/preflight.sh" ]; then
    sh "$CLAUDE_PLUGIN_ROOT/skills/autopilot/lib/preflight.sh" "<spec-path, or empty>" "<remote>" || exit $?
else
    printf '[FAIL] gh-flow:autopilot cannot locate skills/autopilot/lib/preflight.sh under CLAUDE_PLUGIN_ROOT (%s)\n' "${CLAUDE_PLUGIN_ROOT:-unset}" >&2; exit 1
fi
```

**원자 스킬 설치 확인은 모델 판단**(셸은 available skills 를 볼 수 없다) — Related Skills 의 원자
단계가 현재 세션 skills 목록에 없으면 정지.

## Steps — 체이닝 사이 대화 텍스트 0 (CRITICAL CONTRACT)

각 단계는 이전 단계 성공 시에만 진행한다. 각 단계 완료 직후 그 단계의 완료 마커
`printf '[step:gh-flow-autopilot/<id>] OK\n'` 를 출력하고, 바로 다음 `Skill()` 호출로 넘어간다.

- **Step 0a — 계획** — `Skill(superpowers:writing-plans)` — spec →
  `docs/superpowers/plans/YYYY-MM-DD-<topic>.md`. 완료 후
  `printf '[step:gh-flow-autopilot/plan] OK\n'`.
- **Step 0b — 이슈** — `Skill(gh-issue:issue-create, "--no-ask")` — host-aware(`references/host-resolution.md`)로
  추적 이슈 생성, `ISSUE_NUM`·URL 확보. `--no-ask` 는 미결 게이트가 무인 체인을 멈추지 않게
  한다 (dEitY719/dotfiles#1446). 완료 후 `printf '[step:gh-flow-autopilot/issue] OK\n'`.
- **Step 1 — 모드 선택** (`references/mode-heuristic.md`) — `auto` 면 계획을 읽어 판정,
  `mode=<sdd|inline> reason=...` 1줄 로그. `--mode` 우선. 완료 후
  `printf '[step:gh-flow-autopilot/mode] OK\n'`.
- **Step 2 — 구현** — SDD: `Skill(superpowers:subagent-driven-development)`; inline: 계획대로
  직접 TDD 구현·논리 단위 커밋. **Advisor 검증(공통·비생략)**: 영향 범위 테스트·typecheck·lint
  를 직접 실행, 실패면 PR 진행 금지(수정 후 재검증). 완료 후
  `printf '[step:gh-flow-autopilot/implement] OK\n'`.
- **Step 3 — PR** — `Skill(gh-pr:create, "<ISSUE_NUM>")`, `Closes #ISSUE_NUM` 보장, PR URL 에서
  `PR_NUM` 추출. 완료 후 `printf '[step:gh-flow-autopilot/pr] OK\n'`.
- **Step 4 — /simplify** — `Skill(simplify, "<PR_NUM>")`. 품질 픽스 적용·커밋·push. 완료 후
  `printf '[step:gh-flow-autopilot/simplify] OK\n'`.
- **Step 5 — /gh-pr:reply** — `Skill(gh-pr:reply, "<PR_NUM>")` **즉시**. 코멘트 없으면 no-op
  `[SKIP]` 보고. 코멘트 유무와 무관하게 항상 완료 후
  `printf '[step:gh-flow-autopilot/pr-reply] OK\n'`.
- **Step 6 — 보고** — `references/report-template.md` 의 `[OK]/[FAIL]` 구조화(이슈·PR URL·선택
  모드·단계별 상태·검증 근거·남은 사람 몫=리뷰/머지) + AI metrics(soft-fail). 마지막에
  `printf '[step:gh-flow-autopilot/report] OK\n'`.

## 자율성·안전

단계 간 승인/체크인 없음(사용자 사전 위임). **절대 금지**: PR 머지, 디폴트 브랜치 push,
`--force`/`--force-with-lease` push, `--no-verify`, 테스트 실패 상태 PR, spec 없는 자동 실행.
**정지 규칙**: 어느 단계든 하드 실패 시 그 지점에서 정지하고 재개 리포트 출력(이후 단계 자동
스킵). 전체 제약은 `references/constraints.md`, early-stop 가드는 `references/critical-contract.md`.

## Related Skills

원자 단계: `gh-issue:issue-create` · `superpowers:writing-plans` ·
`superpowers:subagent-driven-development` · `gh-pr:create` · `simplify` · `gh-pr:reply`.
사촌: `gh-flow:issue`(spec 이 아니라 이슈 번호에서 시작). 중단 재개: `session:restart`.
