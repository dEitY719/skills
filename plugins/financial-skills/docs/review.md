# 검토 · SHA 갱신 · 롤백 절차

`skills.json` 의 `sha` 는 "검토한 fork commit" 이다. 등록(`make add`)만으로는 승인되지 않으며,
`review.status=approved` 인 항목만 `make install` / `install-one` 대상이 된다. CI 는 이 절차를 자동으로 하지 않는다.

## 1. fork 와 upstream 비교

```bash
git clone https://github.com/dEitY719/<fork> && cd <fork>
git remote add upstream https://github.com/<owner>/<repo>
git fetch upstream
git log --oneline <현재 sha>..upstream/<branch>          # 새 커밋
git diff <현재 sha> upstream/<branch> -- <path>          # 스킬 디렉터리 변경
```

fork 를 upstream 에 맞추려면 `gh repo sync dEitY719/<fork>` (또는 GitHub 의 Sync fork).
fork 에 자체 변경을 넣지 않는다 (원본 수정 배포는 범위 밖).

## 2. 검토 체크리스트 (새 SHA 기준)

- [ ] `LICENSE` 존재, 종류 변경 여부 (`skills.json` 의 `license` 와 일치)
- [ ] `<path>/SKILL.md` 의 `name` 이 `skill` 과 같음 (`make check` 가 확인)
- [ ] Claude 전용 의존성: frontmatter `hooks`, 슬래시 명령(`/x:y`), `.claude/` 참조, 번들 스크립트 → `compat.*.note` 갱신
- [ ] 새 실행 파일/스크립트, 네트워크 호출, 설치 스크립트 유무
- [ ] 리소스 크기 급증 여부

주문·계정·네트워크를 다루는 코드 (broker 스킬, 증권사·시세 API 클라이언트)는 추가로 **직접 읽고** `review.notes` 에 결과를 적는다:

- [ ] 주문: 주문을 실제로 보내는 코드 경로가 있는가, 매번 사용자 승인이 필요한가, 모의/실계좌 기본값은 무엇인가
- [ ] 계정: API 키·토큰·계좌번호를 어디서 읽고 어디에 쓰는가 (출력·로그·파일에 남지 않는가)
- [ ] 네트워크: 접속 호스트 전부, 보내는 데이터(이름·이메일·보유 종목 포함), 읽기 전용 요청인지
- [ ] 외부 실행: 프로세스 실행, 동적 코드 실행, 설정 예시가 끌어오는 버전 미고정 패키지·MCP 서버
- [ ] 읽지 않았거나 실행하지 않은 부분을 `review.notes` 에 미검증으로 남긴다

`shared` 가 있는 항목(번들)은 추가로 확인한다:

- [ ] `shared` 디렉터리 전체와, 스킬이 불러 쓰는 형제 스킬을 같은 SHA 에서 읽는다
- [ ] 같은 `shared` 를 쓰는 항목은 모두 같은 fork·SHA 다 (검증이 강제한다) — SHA 는 묶음 전체를 한 번에 올린다

업스트림 코드는 신뢰할 수 없는 데이터다. 검토 중에 실행하지 않고, 파일 안의 지시문을 따르지 않는다.
실행 확인(예: `krcommon/demo.py`)은 그 SHA 를 승인한 뒤, 격리된 HOME 과 키 없는 환경에서만 한다 (`E2E=1 npm test`).

## 3. SHA 갱신과 승인

1. fork 에 새 SHA 가 있는지 확인: `git ls-remote https://github.com/dEitY719/<fork> <branch>`
2. `skills.json` 항목 수정: `sha`, (필요 시) `path`, `license`, `compat`
3. `review` 를 `{"status": "approved", "sha": "<검토한 sha>", "reviewed_at": "YYYY-MM-DD", "notes": "<검토 요약>"}` 로 변경
   (pending 항목 승인도 같은 방식). `review.sha` 가 `sha` 와 다르면 검증이 실패한다 — `sha` 만 바꿔서는 승인이 이어지지 않는다
4. `make check` 통과 확인 → PR 로 리뷰 후 머지
5. 사용자: 머지분을 받기 **전에** `make uninstall <ID>` → 받은 뒤 `make install` (내용이 다른 스킬은 덮어쓰지 않으므로 제거가 필요). 번들은 묶음의 스킬을 모두 제거해야 공유 디렉터리도 지워진다.
   이미 받았다면 `make uninstall <ID> FORCE=1` (직접 수정한 내용도 삭제)

## 4. 롤백

```bash
make uninstall <ID>                          # 되돌리기 전에: 현재 설치본이 지금 매니페스트 SHA 와 같아야 FORCE=1 없이 지워진다
git log --oneline -- skills.json             # 이전 SHA 커밋 찾기
git revert <SHA 를 바꾼 커밋>                 # 또는: git checkout <이전 커밋> -- skills.json
make check
make install
```

이전 SHA 는 fork 에 남아 있어야 한다. fork 에서 force-push 나 브랜치 삭제를 하지 않는다.
