# 설치 · 호환성 검증 기록

## CLI: skills@1.10.0 (고정)

`npx -y skills@1.10.0` 로 확인한 동작 (2026-12-04, 같은 설치 스크립트를 쓰는 design-skills 에서 확인):

> 이후 이 도구는 사용자 범위(`-g`) 설치만 지원한다. 아래의 project / `SCOPE=global` 기록은 당시 명령 그대로다.

- `add <로컬 경로> --skill <name> -a claude-code codex opencode hermes-agent -y --copy` 로 로컬 checkout 에서 설치된다.
  `--copy` 를 항상 써서 설치본이 임시 checkout 을 가리키지 않게 한다. 설치본은 원본 디렉터리와 바이트 단위로 같다.
- `add <경로> --list` 는 설치 없이 스킬 목록만 보여준다.
- 원격 소스의 `#<ref>` (commit SHA 포함) 를 지원한다 (`cloneRepo` 가 branch 로 실패하면 SHA fetch 로 재시도).
  그래도 이 도구는 SHA 로 직접 checkout 하고 `git rev-parse HEAD` 를 확인한 로컬 경로를 넘긴다.
  설치 전에 HEAD 를 확인하고 결과를 원본과 비교하기 위해서다.
- 같은 스킬을 다시 `add` 하면 내용이 달라도 exit 0 으로 덮어쓴다 (충돌 감지 없음).
  → 설치기가 대상 디렉터리를 미리 비교한다 (같으면 건너뜀, 다르면 실패).
- 프로젝트 설치는 `TARGET_DIR/skills-lock.json` 에 `sourceType: "local"`, `source: <임시 checkout 상대 경로>` 를 쓴다.
  임시 디렉터리가 사라지면 `npx skills install` 로 복원할 수 없다. 재현 경로는 매니페스트 SHA 기반 `make install`.
  global 설치는 `~/.agents/.skill-lock.json` 에 기록한다.
- `remove <name> -g -a <agents...> -y` (E2E, 격리 HOME, 2026-12-04): 지정 에이전트의 global 폴더와 `~/.agents/.skill-lock.json` 항목을 지운다.
  다른 감지된 에이전트가 같은 이름의 설치본을 가지면 공유 디렉터리와 lock 항목을 남긴다(`isStillUsed`).
  → `make uninstall` 은 선택하지 않은 에이전트의 설치본이 남을 때 CLI 를 부르지 않고 선택한 폴더만 지운다.
- 텔레메트리 끄기: 설치기는 CLI 에 `DO_NOT_TRACK=1 DISABLE_TELEMETRY=1` 을 넘긴다.
- global 경로는 환경 변수를 따른다: claude-code 는 `CLAUDE_CONFIG_DIR`(없으면 `~/.claude`), hermes-agent 는 `HERMES_HOME`(없으면 `~/.hermes`).
  codex·opencode 는 `CODEX_HOME` 과 무관하게 `~/.agents/skills`. `CLAUDE_CONFIG_DIR` 을 쓰는 환경에서 global 설치는 그 디렉터리로 간다.

| agent | project | global |
|---|---|---|
| claude-code | `.claude/skills/<name>` | `${CLAUDE_CONFIG_DIR:-~/.claude}/skills/<name>` |
| codex | `.agents/skills/<name>` | `~/.agents/skills/<name>` |
| opencode | `.agents/skills/<name>` | `~/.agents/skills/<name>` |
| hermes-agent | `.hermes/skills/<name>` | `${HERMES_HOME:-~/.hermes}/skills/<name>` |

## 실제 설치 e2e (2026-12-22)

환경: Node v24.23.0, git 2.43.0, Linux (WSL2), skills@1.10.0. 명령: `E2E=1 npm test` (`test/e2e.test.mjs`).
격리 HOME (`CLAUDE_CONFIG_DIR`/`HERMES_HOME`/`CODEX_HOME` 해제), 대상은 fork `3d0f4ef6986f4984b7c6bd46f7ff4f87744c3abd` 의 trader-* 11개.

- 설치: 11개 스킬 × 네 agent → `.claude/skills`, `.agents/skills`, `.hermes/skills`. 각 디렉터리가 해당 SHA 의 원본과 파일·내용까지 같다.
- 재실행: 44건 모두 "이미 설치됨 (같은 SHA 내용)", exit 0.
- 제거 (trader-broker): 일부 에이전트만 제거하면 나머지 설치본과 lock 항목이 남고, 마지막 제거에서 lock 항목도 사라진다.

### 국내 번들 (2026-12-22, 같은 환경, Python 3.13.5)

대상은 fork `3b0d463099d5a8a8b2bc39d1f093b2fcccf77472` 의 trader-kr-* 17개와 `krcommon`. `skills@1.10.0` 은 스킬 폴더만 복사하므로 `krcommon` 은 설치기가 복사한다.

- 설치: 미국 11개와 함께 28개 스킬 × 네 agent, 그리고 세 skills 디렉터리의 `krcommon` 이 SHA 원본과 같다. 재실행은 112건 모두 "이미 설치됨".
- 데모: `~/.agents/skills/krcommon/demo.py --replays 500` 이 설치 위치에서 exit 0 (격리 HOME, 환경 변수는 PATH 와 HOME 만). 실제 시세·키·주문 경로는 실행하지 않았다.
  네트워크를 끊은 namespace(`unshare -rn`)에서 같은 SHA 의 checkout 으로도 exit 0 (수동 1회; `npm test` 의 E2E 는 네트워크를 막지 않는다).
- 제거: 스킬을 하나씩 제거하면 `krcommon` 은 16개째까지 남고 17개째와 함께 지워진다. 데모가 만든 `__pycache__` 는 수정으로 보지 않는다.

## 하네스 실제 실행: 미검증

네 하네스 모두 스킬 로드·실행은 확인하지 않았다. 설치 경로 확인과 실제 실행은 별개다.
확인하면 `skills.json` 의 `compat.<agent>.status` 를 `ok`/`fail` 로 바꾼다.
