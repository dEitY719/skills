# Issue Stage 계약 — 감지와 계약 섹션 (Step 3)

대상 저장소가 **Issue Stage 계약**을 선언했으면(dEitY719/dotfiles#2565) Step 3 은 본문 골격에
계약 섹션을 merge 한다. 선언하지 않은 저장소의 본문은 현행 골격 그대로다 — 이 스킬은 임의 저장소를
대상으로 하고, 미선언 저장소에 착수 승인 줄을 강제하면 템플릿 마찰로 관행이 버려진다.

## 1. 감지 (유일한 기준)

대상 저장소에 `docs/.ssot/issue-stage-contract.md` 가 있으면 계약 저장소, 없으면 미선언 저장소다.
다른 감지 기준은 쓰지 않는다. 원격(기본 브랜치)을 `gh api` 로 확인한다. 404 는 대상 저장소의 확정 답이라
그대로 미선언이다 — 로컬 파일로 뒤집지 않는다(fork·다른 브랜치의 파일이 미선언 저장소에 계약 섹션을 붙이는 것을 막는다).
네트워크·인증·rate limit 처럼 원격이 답하지 못한 경우에만 Step 1 의 로컬 체크아웃 파일로 대체하고 `[WARN]` 을 남긴다.

```bash
CONTRACT=0
if _err=$(GH_HOST="$TARGET_HOST" gh api \
    "repos/$TARGET_REPO/contents/docs/.ssot/issue-stage-contract.md" --silent 2>&1); then
    CONTRACT=1
else
    case "$_err" in
    *"HTTP 404"*) ;;
    *)  [ -f "$(git rev-parse --show-toplevel)/docs/.ssot/issue-stage-contract.md" ] && CONTRACT=1
        printf '[WARN] 계약 감지: 원격 확인 실패 — 로컬 체크아웃으로 판단 (CONTRACT=%s)\n' "$CONTRACT" >&2 ;;
    esac
fi
echo "CONTRACT=$CONTRACT"
```

`DISCUSSION_MODE=1` 이면 감지하지 않는다 — RFC 는 AC 확정 전 단계다.

## 2. 보편 형식 — AC-ID + 검증 방법 (모든 저장소)

`feat` 골격의 `수용 기준 (Acceptance Criteria)` 은 계약 여부와 무관하게 이 형식이다:

```markdown
- [ ] AC-1: <관찰 가능한 조건> — 검증: <UT 커맨드/수동/스크립트>
```

## 3. 계약 저장소 한정 섹션 (`CONTRACT=1`)

골격의 나머지 구조(TL;DR/배경/대안 등)는 유지하고, 아래 섹션을 `References`(`참고 (References)`) 바로 앞에, 그 절이 없으면(`misc`) 본문 끝에 merge 한다.
`feat` 이외 8종(docs/chore/perf/refactor/test/fix/misc/verify)은 골격에 AC 섹션이 없으므로
`## 수용 기준 (Acceptance Criteria)` 도 2절 형식으로 함께 넣는다 (`fix`/`verify` 의 검증
섹션은 그대로 두고 AC 가 그 섹션을 참조해도 된다).

```markdown
## Scope
- 허용 경로: <이 이슈가 건드려도 되는 경로>
- 제외: <건드리지 않는 경로·시스템>

## Budget
<선택 — 시간·변경 규모 상한. 없으면 섹션 생략>

## 수용 기준 (Acceptance Criteria)
- [ ] AC-1: <관찰 가능한 조건> — 검증: <UT 커맨드/수동/스크립트>

## AC 확정 기록 (Ready)
- [ ] 착수 승인: YYYY-MM-DD · 확정 리비전 <commit SHA 또는 AC 확정 댓글 URL> · 승인자(사람)
```

`AC 확정 기록` 의 체크박스는 **미체크로 둔다** — 착수 승인은 사람의 기록이고, 스킬이 대신 채우지
않는다. `--no-ask` 여도 마찬가지다.

### 축약 규칙 (계약 인용)

사소한 수정(오탈자, 문서 정리)은 **Objective·AC-1·`AC 확정 기록`만 남긴 축약 본문**을 허용한다.
이때 `## TL;DR` 대신 `## Objective` 한 섹션을 쓴다. **`AC 확정 기록`은 축약해도 생략하지
않는다.**

```markdown
## Objective
<한 줄>

## 수용 기준 (Acceptance Criteria)
- [ ] AC-1: <관찰 가능한 조건> — 검증: <방법>

## AC 확정 기록 (Ready)
- [ ] 착수 승인: YYYY-MM-DD · 확정 리비전 <commit SHA 또는 AC 확정 댓글 URL> · 승인자(사람)
```

## 4. 미선언 저장소 (`CONTRACT=0`)

`Scope`·`Budget`·`AC 확정 기록 (Ready)` 을 추가하지 않는다. 골격은 현행 그대로다 (2절 형식의
`feat` AC 만 보편 적용).
