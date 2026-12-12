# Prevention issue filing (Step 5)

## 호스트 판별 — GHES 전제 금지

이 스킬은 internal PC 에서 주로 쓰이지만, **호스트를 GHES 로 가정하지
는 않**다. 이중 로그인 환경에서 호스트를 잘못 지정하면 gh 가 다른 서버에
이슈를 만든다 (dEitY719/dotfiles#1403).

1. `git remote -v` 로 fork pair 여부 확인 (예: origin = GHES mirror,
   upstream = github.com).
2. 이슈 트래커는 **사용자가 그 프로젝트의 이슈를 실제로 관리하는 리모트**가
   기본이다 — fork pair 면 upstream, 단일 리모트면 그 리모트.
3. 판별이 안 되면 1줄 질문으로 확인한다. 절대 추측하지 않는다.
4. 모든 `gh` 호출에 `GH_HOST=<host>` 와 `--repo <owner>/<repo>` 를 둘 다
   명시한다.

## 이슈 작성

- 타이틀: conventional commit 형식 `<type>(<scope>): <한 줄>`. 예방 구조
  개선은 `feat`/`refactor`, 빠진 규칙 적용은 `chore`/`fix`.
- 본문에 반드시 포함: 충돌한 파일·merge 커밋·날짜, 양측이 고친 내용,
  근본원인 판정(어떤 분류, 왜), 제안, 검토한 대안, 수용 기준. 과압축 금지.
- 이슈에 열린 설계 질문이 있으면 등록 전에 사용자에게 묻는다. 근본원인과
  해결책이 명확하면 승인 대기 없이 등록한다(사용자의 상시 지시: "개선할
  부분이 있으면 신규 이슈로 등록해").
- 저장소가 `.gh-issue-defaults.yml`(auto-label)이나 ai-metrics footer 정책을
  쓰면 따른다. `gh-issue:issue-create` 스킬이 설치된 하네스면 그 스킬에
  위임하는 것이 기본 경로다.

## 금지

- 호스트 추측 후 이슈 생성.
- 본문 없는 타이틀뿐인 이슈, 근거 없는 "충돌이 반복될 것 같다".
- `git merge --abort` 로 되돌린 뒤 이슈만 등록하고 sync 를 완료하지 않기.
