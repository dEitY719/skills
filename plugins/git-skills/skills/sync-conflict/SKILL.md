---
name: sync-conflict
description: Resolve a git sync merge conflict, finish the sync, then review the root cause and file a prevention issue if the pattern will repeat. Use when git sync stops at 'merge conflict' or the user says 'conflict 해결해', 'git sync 완료해', '충돌 발생, 해결해'.
disable-model-invocation: true
license: MIT
allowed-tools: Bash, Read, Edit, Write, Grep, Glob
---

# git:sync-conflict

`git sync`(dotfiles 전역 alias: origin + upstream → 로컬 main → push)가 병합
충돌로 멈췄을 때, 해결 → sync 완료 → 근본원인 회고 → 재발 방지 이슈 등록까지
한 번에 끝낸다.

## Help

arg #1 이 `-h`/`--help`/`help` 면 [references/help.md](references/help.md) 를
그대로 출력하고 종료한다. git 호출도 하지 않는다.

## Step 0: Preflight

- git repo 확인. 진행 중 병합 감지: `git rev-parse -q --verify MERGE_HEAD`.
- MERGE_HEAD 도 unmerged 파일도 없고 사용자가 sync 를 요청한 경우: 먼저
  `git sync` 를 실행하고, 충돌이 나면 이 스킬을 다시 적용한다.
- **`git merge --abort` 금지.** 이미 한 해결 작업은 보존한다 — `git sync` 는
  MERGE_HEAD 를 감지해 남은 단계를 멱등하게 이어간다.

## Step 1: Survey

```
bash skills/sync-conflict/lib/survey.sh          # repo root 기준
bash skills/sync-conflict/lib/survey.sh <path>   # 다른 디렉토리 지정
```

출력: MERGE_HEAD 커밋·MERGE_MSG(어느 remote 병합인지), unmerged 파일 목록
(UU/AA/DU/AU), remotes. 저장소에 충돌 예방 SSOT 가 있으면 먼저 읽는다
(dotfiles 예: `git/doc/README.md` → "충돌 예방 원칙"). 그 규칙이 이 스킬보다
우선한다.

## Step 2: 파일별 분류·해결

각 충돌 파일을 하나씩 분류한다. 판별 기준과 저장소별 재생성 절차의 상세는
[references/resolution.md](references/resolution.md).

1. **생성물** — 헤더가 "자동 생성"/"직접 편집 금지"를 선언하는 문서.
   마커를 손으로 편집하지 않는다. 병합된 트리에서 SSOT 생성기로 재생성한다.
2. **명확한 코드 충돌** — 양측 커밋의 의도를 읽어 합집합 또는 한쪽 선택을
   판정하고 편집으로 해결한다.
3. **모호한 충돌** — 추측 금지. 양측 diff 요약과 함께 사용자에게 묻는다.
4. **DU/AU (한쪽 삭제)** — 삭제 커밋의 메시지로 의도를 확인한 뒤 판정한다.

해결한 파일은 즉시 `git add`. 모두 끝나면 `git status --short` 로 unmerged
파일이 0개임을 확인한다.

## Step 3: sync 재개

```
git sync
```

MERGE_HEAD 감지 → merge 커밋 → 남은 fetch/merge/push 완료. push 거부나 새
충돌이 나면 Step 1 부터 반복한다.

## Step 4: 근본원인 회고

[references/root-cause.md](references/root-cause.md) 의 분류표로 이번 충돌을
판정한다:

- **불가피** (릴레이 지연 + 같은 줄 수정): 재생성 절차로 대응한 것으로 종결.
- **예방 가능** (집계 라인, 공유 파일의 fork 전용 항목, 생성 카운터, 기계적
  원인): Step 5 로 간다.

## Step 5: 예방 이슈 등록 (예방 가능 + 반복 예상일 때만)

1회성이면 스킵하고 리포트에 이유를 남긴다. 예방 가능하면
[references/issue-filing.md](references/issue-filing.md) 절차를 따른다:

- **호스트는 리모트에서 판별 — GHES 를 전제하지 않는다.** fork pair 면
  upstream 트래커가 기본이고, 모호하면 묻는다.
- conventional-commit 타이틀 + 근거(충돌 파일·커밋·재발 이력)를 담은 본문으로
  등록하고 URL 을 리포트한다.

## 중단 정책

각 단계에서 예상과 다른 결과(해결 후에도 unmerged 잔여, sync push 거부,
판별 불가 파일)가 나오면 즉시 그 지점에서 중단하고 원인을 리포트한다.
추측으로 다음 단계를 진행하지 않는다.

## Report

```
[OK] git:sync-conflict — <repo>
  conflicts: <n>개 (<분류 요약>)
  sync: 완료 (<push 요약>)
  root-cause: <불가피 | 예방 가능> — <한 줄>
  issue: <URL | 1회성 — skip>
Next: 예방 이슈를 구현하려면 gh-flow:issue 등으로 이어가거나 그대로 종료.
```

실패 시 `[FAIL]` + 실패 지점·원인을 같은 형식으로 출력한다.
