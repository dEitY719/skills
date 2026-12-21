# reviewer 하네스 목록 (PC 모드별)

`review-all`(gh-verify)과 `issue-review-all`(gh-issue)의 기본 reviewer lane 목록이다. 이 문서가 결정 기록이고, 코드 SSOT는 `plugins/gh-issue-skills/lib/review-lanes.sh` 한 곳이다 (skills#34).

## 모드별 목록

| 모드 | 기본 lane |
|---|---|
| external | claude, opencode, hermes |
| internal | claude, claude-onprem, opencode, opencode-onprem, hermes, omp |
| public | claude, codex, opencode, agy, hermes (미확정, TODO) |
| 모드 파일 없음, 읽기 불가, 알 수 없는 모드 | claude, codex, opencode, agy, hermes (기존 기본값) |

## external 결정

- codex, agy 는 구독을 잠시 중단해서 제외했다. 구독을 재개하면 `review-lanes.sh` 의 external 줄에 다시 넣는다.
- gemini 는 이 PC 에 설치돼 있지 않아 목록에 없다.

## internal 주의

- codex, gemini 는 바이너리가 있어도 쓸 수 없고 agy 는 미설치라 목록에서 뺐다.
- `claude-onprem`, `opencode-onprem`, `omp` 는 vendored 엔진(`ai_cli_run.sh`)이 아직 모르는 이름이라 실행하면 `skip(Unknown --ai value ...)` 가 된다. dotfiles 에서 엔진을 고치고 vendored 복사본을 재동기화해야 실제로 돈다.

## 동작 규칙

- 모드는 `~/.dotfiles-setup-mode` 에서 읽는다. 환경변수 `DOTFILES_SETUP_MODE` 가 파일보다 우선한다.
- 목록에 없는 하네스는 실행을 시도하지 않고 처음부터 제외한다.
- `--ai` / `--lanes` 로 명시하면 모드 목록보다 우선한다.
- 복사본은 SSOT 와 byte-identical 이어야 한다. `tests/review-lanes-sync.sh` 가 검사한다. SSOT 를 고친 뒤 복사본을 다시 복사한다.
