# git:sync-conflict — Help

## Arguments

| Option | Description | Default |
|--------|-------------|---------|
| `[repo-path]` | Positional 1 — `lib/survey.sh` 용 대상 디렉토리. | 현재 디렉토리 |

스킬 자체는 인자 없이 상황 트리거로만 동작한다. 표의 인자는 Step 1 의
survey 헬퍼(`lib/survey.sh`) 것이다.

## 동작 요약

1. 진행 중 병합(`MERGE_HEAD`) 감지 — 없고 sync 요청이면 먼저 `git sync`.
2. 충돌 파일 분류: 생성물(재생성) / 코드 충돌(의도 분석) / 모호(질문) / 삭제.
3. `git add` 후 `git sync` 재개 — merge 커밋 + 남은 단계 + push 완료.
4. 근본원인 판정(불가피 vs 예방 가능).
5. 예방 가능 + 반복 예상이면 호스트를 리모트에서 판별해 이슈 등록.

## 금지

- `git merge --abort` (해결분 보존이 멱등 재개의 핵심)
- 생성물의 충돌 마커 손편집
- 모호한 충돌의 추측 해결
- 호스트 추측 후 `gh issue create`
