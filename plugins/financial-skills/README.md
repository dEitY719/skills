> 개발은 dEitY719/skills (`plugins/financial-skills/`)에서 합니다. 이 저장소는 배포용 읽기 전용 미러입니다.

# financial-skills

금융·주식 에이전트 스킬 포크 카탈로그와 멀티 하네스 일괄 설치 도구.

> **투자 권유가 아님**: 이 카탈로그와 여기서 설치하는 스킬은 교육·점검용 도구이며 투자 자문이나 매매 권유가 아니다.
> 매매 판단과 손실 책임은 사용자에게 있다. 항목의 `approved` 는 코드 검토를 통과했다는 뜻일 뿐, 수익성이나 계산 정확성을 보증하지 않는다.

스킬 파일을 복사해 두지 않는 **카탈로그**다. 각 GitHub fork 가 실행 원본이고,
[`skills.json`](skills.json) 매니페스트가 출처와 검토 승인한 fork commit SHA 의 SSOT 다.
설치는 SHA 로 checkout 한 임시 복제본을 고정 버전 CLI(`npx -y skills@1.10.0`)에 넘긴다.
git submodule 은 쓰지 않는다.

## 전제 조건

- Node.js 22+ (`npx` 포함), Git, 네트워크 (GitHub 와 npm registry)
- `make add` 는 GitHub CLI 로그인 필요: `gh auth login`
- 매니페스트의 fork 는 공개 URL 이다. private fork 는 git/gh 인증이 별도로 필요하다.

## 설치

```bash
git clone https://github.com/dEitY719/skills && cd skills/plugins/financial-skills
make list                                                    # 항목과 검토 상태
make status                                                  # 에이전트별 설치 여부 (존재 여부만)
make install DRY_RUN=1                                       # 계획만 표시 (이미 있는 대상은 [이미 있음])
make install                                                 # 승인된 스킬 전부(미국 11 + 국내 17), 네 하네스
make install-one SKILL=trader-news AGENTS='claude-code codex' # 한 항목만 (trader-kr-* 는 아래 번들 참고)
make uninstall trader-news                                   # 한 항목 제거
```

- 설치는 항상 사용자 범위다 (CLI `-g`, 홈 디렉터리에서 실행). 프로젝트 범위 설치는 지원하지 않는다.
  `AGENTS` 기본값은 네 개 전부.
- `review.status=approved` 항목만 설치한다. `pending` 은 SKIP 으로 표시되고, `install-one` 으로 지정하면 실패한다.
- 각 항목마다 fork 를 SHA 로 shallow fetch 하고 `git rev-parse HEAD` 가 매니페스트 SHA 와 같은지 확인한다.
  fetch 실패나 SHA 불일치는 그 항목을 실패시킨다. 최신 branch 로 대체하지 않는다.
- 이미 같은 이름의 스킬이 있으면 내용을 비교한다. 같으면 "이미 설치됨"으로 건너뛰고(재실행 안전),
  다르면 덮어쓰지 않고 실패한다. CLI 자체는 충돌을 감지하지 않고 덮어쓰므로 이 사전 검사가 보호막이다.
- 묶음만 고르는 옵션은 없다. `make install` 은 모의 주문(trader-kr-broker)과 실계좌 조회(trader-kr-journal) 스킬도 설치한다.
  원하지 않으면 `install-one` 으로 필요한 것만 설치하거나, 설치 후 `make uninstall <ID>` 로 뺀다.
- 일부 항목이 실패하면 항목별 OK/FAIL 요약을 출력하고 0 이 아닌 코드로 종료한다.

설치 위치 (skills@1.10.0, 검증 기록: [docs/compatibility.md](docs/compatibility.md)):

| agent | 위치 |
|---|---|
| claude-code | `${CLAUDE_CONFIG_DIR:-~/.claude}/skills/<name>` |
| codex, opencode | `~/.agents/skills/<name>` (공유) |
| hermes-agent | `${HERMES_HOME:-~/.hermes}/skills/<name>` |

`shared` 가 있는 항목(국내 묶음)은 공유 디렉터리도 스킬의 형제 위치(`<skills 디렉터리>/krcommon`)에 함께 놓는다. [번들](#번들-국내-묶음과-krcommon) 참고.

모노레포 루트에서는 `make -C plugins/financial-skills <target>` 로 실행한다.

## 제거 · 업데이트 · 재현 · 롤백

- **제거**: `make uninstall <ID>` (`<ID>` 는 `make list` 의 ID 열, 한 번에 하나. pending 항목도 가능).
  예: `make uninstall trader-news` → `trader-news` 폴더를 선택한 에이전트(기본 네 개)에서 제거한다.
  - 설치본이 고정 SHA 내용과 다르면(직접 수정함) 삭제하지 않고 실패한다. 그래도 지우려면 `FORCE=1`.
  - `DRY_RUN=1` 은 제거 후보만 표시하며 내용 비교는 생략한다. 설치되어 있지 않으면 "설치되지 않음" 으로 끝난다(exit 0).
  - codex 와 opencode 는 `~/.agents/skills` 를 공유하므로 한쪽만 지정해도 둘 다에서 사라진다(출력에 표시).
  - 제거는 `skills@1.10.0 remove -g` 로 해서 CLI 의 `~/.agents/.skill-lock.json` 과 어긋나지 않는다.
    선택하지 않은 에이전트의 설치본이 남는 경우에는 CLI 를 부르지 않고 선택한 폴더만 지워 lock 항목을 유지한다.
    symlink 등으로 같은 설치 경로를 공유하면 해당 에이전트를 모두 지정해야 한다.
  - `FORCE=1` 없는 제거는 비교를 위해 fork 에서 고정 SHA 를 받는다. 오프라인이거나 fork/SHA 가 사라졌으면 실패하고
    파일은 그대로 둔다 — 직접 수정하지 않은 것이 확실할 때만 `FORCE=1`.
  - 매니페스트에서 빠진 항목은 `make uninstall` 대상이 아니다: `npx -y skills@1.10.0 remove <skill-name> -g -y`.
  - 이전 버전의 프로젝트 범위 설치본은 그 프로젝트에서 `npx -y skills@1.10.0 remove <skill-name> -y` 로 정리한다.
  - `FORCE=1` 은 make 명령줄에 줄 때만 유효하다 (환경 변수는 무시).
- **업데이트**: [docs/review.md](docs/review.md) 절차로 새 SHA 를 검토해 `skills.json` 에 반영한다.
  사용자는 새 `skills.json` 을 받기 **전에** `make uninstall <ID>` → 받은 뒤 `make install`.
  이미 받았다면 기존 설치본이 새 SHA 와 달라 `make uninstall <ID> FORCE=1` 이 필요하다 (직접 수정한 내용도 삭제).
  제거하지 않으면 내용이 달라 충돌로 실패한다(의도된 동작).
- **재현**: 다른 checkout/머신에서 같은 `skills.json` 커밋으로 `make install` 을 실행한다. 설치 내용은 SHA 로 결정된다.
  CLI 의 `~/.agents/.skill-lock.json` 은 임시 checkout 경로를 출처로 기록하므로
  `npx skills update` 로는 복원되지 않는다. 복원 경로는 `make install` 이다.
- **롤백**: `make uninstall <ID>` → `skills.json` 을 이전 SHA 커밋으로 되돌린다 (`git revert <commit>` 또는
  `git checkout <old-commit> -- skills.json`) → `make install`.

## 번들: 국내 묶음과 krcommon

`trader-kr-*` 17개는 공유 Python 디렉터리 `krcommon/` 을 `../krcommon` 으로 불러온다. `skills` CLI 는 스킬 폴더만 복사하므로
이 설치기가 `skills.json` 의 `shared: ["krcommon"]` 을 보고 같은 SHA 의 `krcommon` 을 직접 복사·비교·제거한다.

- 설치: 스킬마다 옆에 `krcommon` 이 없으면 복사하고, 같으면 그대로 둔다. **이름이 같은 다른 내용의 폴더가 있으면 번들의 스킬을
  하나도 설치하지 않고** 실패한다(덮어쓰지 않음). 일부 스킬만 실패해도 `FAIL  번들 krcommon: n/17개 스킬 실패` 로 요약하고 0 이 아닌 코드로 끝난다.
- 제거: 같은 skills 디렉터리에 `krcommon` 을 쓰는 스킬이 남아 있으면 두고, 마지막 스킬과 함께 지운다. 고친 `krcommon` 은 `FORCE=1` 없이는 지우지 않는다.
  `npx skills remove` 로 직접 지우면 `krcommon` 은 남는다.
- 묶음 전체 제거: `for id in $(make -s list | awk '$1 ~ /^trader-kr-/ {print $1}'); do make uninstall $id; done`
- 다른 스킬의 코드를 불러 쓰는 스킬이 있어 전부 설치를 권한다: trader-kr-broker 는 risk·journal, trader-kr-today 는
  scanner·entry·exit·timemachine·budget·risk·journal, trader-kr-invest 는 masters, trader-kr-notes 는 invest 가 필요하다. `install-one` 은 이것들을 함께 설치하지 않는다.
- **`agents/trader-kr-analyst.md` 는 설치하지 않는다.** CLI 가 스킬만 설치하기 때문이다. trader-kr-masters 의 `SKILL.md` 가 이 에이전트를 언급하지만 이 카탈로그의 설치본에는 없다.
- 키 없는 데모 (합성 자료, 네트워크 안 씀. 하위 스킬 9개가 필요하므로 묶음 전체를 설치한 뒤):
  `python3 ~/.agents/skills/krcommon/demo.py --dir trader-kr-demo`
- `make add` 는 공유 디렉터리를 감지하지 않는다. 그런 저장소는 등록 뒤 `skills.json` 항목에 `shared` 를 직접 적는다.
  `shared` 는 스킬 폴더 바로 옆에 있는 디렉터리의 이름이다. 스킬 이름·스킬 경로와 겹치면 검증에서 거부한다.

## 새 스킬 저장소 추가 (`make add`)

미리보기 → 선택 → 적용 → 검토 → 설치:

```bash
make add REPO=https://github.com/OWNER/xxx-trader.git                         # 1. 읽기 전용 미리보기
make add REPO=https://github.com/OWNER/xxx-trader.git SKILL=xxx-trader APPLY=1 # 2-3. 선택 + 적용
# 4. docs/review.md 로 검토 후 skills.json 의 review.status 를 approved 로, review.sha 를 검토한 sha 로 바꿔 커밋
make install-one SKILL=xxx-trader                                              # 5. 설치
```

- 미리보기: upstream 메타데이터, 기본 브랜치 HEAD SHA, 라이선스, 발견된 `SKILL.md` 이름/경로,
  예상(또는 기존) fork URL, 기존 등록 여부. 같은 이름의 저장소가 이 upstream 의 fork 가 아니면 `APPLY=1` 이 중단된다고 표시한다.
  clone 은 hook 을 끄고 받기만 하며 저장소 코드나 설치 스크립트를 실행하지 않는다.
- `APPLY=1` 만 외부 변경을 만든다: upstream 을 parent 로 하는 기존 fork 를 재사용하고, 없으면 `gh repo fork --clone=false` 로 만든다(GitHub 에 남는 부작용).
  같은 이름의 다른 저장소, 다른 upstream 의 fork, 인증/네트워크 오류는 설명하고 중단한다.
  `APPLY=1` 은 make 명령줄에 직접 줄 때만 유효하다(셸 환경 변수 `APPLY` 는 무시). `DRY_RUN=1` 과 함께 주면 거부한다.
  fork 의 기본 브랜치가 고정 SHA 를 포함하지 않으면(오래된 fork) 등록하지 않고 `gh repo sync <fork>` 후 재실행을 안내한다.
  `gh` 호출은 상속된 `GH_HOST` 와 무관하게 항상 github.com 으로 고정된다.
- 스킬이 여러 개면 비대화형 실행에서 `SKILL=<정확한 이름>` 이 필수다(터미널이면 선택 프롬프트).
- 새 항목은 `review.status=pending`, 호환성 `unverified` 로 기록된다. 승인 전에는 설치되지 않는다.
- 같은 upstream+skill 재등록은 기존 항목만 보여준다. id 또는 skill name 충돌은 중단한다(id 만 겹치면 `ID=<새 id>`).
- 라이선스(GitHub 메타데이터 + LICENSE 파일)나 `SKILL.md` 를 확인할 수 없으면 등록하지 않는다.
- 매니페스트는 전체 검증 후 임시 파일 + rename 으로 원자적으로 기록한다.

실패 복구: fork 생성 뒤 등록이 실패해도 fork 는 지우지 않는다. 원인(예: fork 브랜치에 SHA 없음 → `gh repo sync <fork>`)을
해결하고 출력된 명령으로 재실행하면 기존 fork 를 재사용한다. 기존 매니페스트는 실패 시 바뀌지 않는다.

## 출처와 라이선스

| 묶음 | 스킬 (id 와 같음) | upstream | fork | SHA | 라이선스 |
|---|---|---|---|---|---|
| 미국 주식 단타 | trader-alerts, trader-analyst, trader-broker, trader-budget, trader-entry, trader-exit, trader-news, trader-pelosi, trader-risk, trader-scanner, trader-timemachine | [Jakeschincariol/day-trader-skill](https://github.com/Jakeschincariol/day-trader-skill) | [dEitY719/day-trader-skill](https://github.com/dEitY719/day-trader-skill) | `3d0f4ef` | MIT (© 2026 Jake Schincariol) |
| 국내 주식 (번들) | trader-kr-alerts, trader-kr-broker, trader-kr-budget, trader-kr-earnings, trader-kr-entry, trader-kr-exit, trader-kr-insider, trader-kr-invest, trader-kr-journal, trader-kr-lab, trader-kr-masters, trader-kr-news, trader-kr-notes, trader-kr-risk, trader-kr-scanner, trader-kr-timemachine, trader-kr-today | [sinkytiger/day-trader-skill-kr](https://github.com/sinkytiger/day-trader-skill-kr) | [dEitY719/day-trader-skill-kr](https://github.com/dEitY719/day-trader-skill-kr) | `3b0d463` | MIT (© 2026 Jake Schincariol, sinkytiger). trader-kr-masters 의 논지 추적 부분은 Apache-2.0 |

스킬 내용의 저작권은 각 원저작자에게 있다. 이 저장소는 스킬 파일을 포함하지 않는다.
라이선스 전문과 고지(국내 묶음은 `LICENSES/`, `THIRD_PARTY_NOTICES.md` 포함)는 스킬 폴더 밖에 있어 설치본에 복사되지 않는다. 설치본을 재배포하려면 fork 에서 함께 가져간다.

## 사용 전에 알아둘 것

- 미국 묶음은 스킬끼리 import 는 없지만 작업 디렉터리의 `trader/` 아래 JSON 파일로 결과를 넘긴다
  (scanner → news → entry → exit → timemachine → budget → risk → broker). 전부 설치해 같은 SHA 로 맞추는 것을 권장한다.
- 이 도구는 API 키·계정·주문을 설정하지 않고 비밀값을 읽거나 쓰지 않는다. 설치 중에 스킬 코드를 실행하지도 않는다.
- `SEC_USER_AGENT`(이름·이메일)는 trader-analyst 와 trader-news 가 SEC 요청 헤더로 보낸다. 사용자가 직접 환경 변수나
  `trader/config.json` 의 `sec_user_agent` 에 넣는다. `trader/` 에는 보유 종목과 주문 기록도 쌓이므로 커밋하지 않는다.
- **trader-broker**: 스크립트는 주문서만 만들고, 실제 주문은 사용자가 따로 설치하는 브로커 MCP(Alpaca, IBKR)가 한다.
  - 그 MCP 서버는 이 카탈로그의 검토 범위 밖이다. 예시 설정의 `uvx alpaca-mcp-server` 는 버전을 고정하지 않는다.
  - 주문 도구를 항상 허용으로 두지 않는다. 매번 승인이 유일하게 강제되는 게이트다.
  - 주문서의 PAPER 표시는 `trader/config.json` 값이다. 실제 모의 계정인지는 브로커 화면에서 확인한다.

국내 묶음 (`trader-kr-*`):

- 스킬이 읽는 키는 사용자가 본인 터미널에서 등록한다: `python3 <skills 디렉터리>/krcommon/keys.py status` (토스증권, KRX, OpenDART, 한국투자증권 모의투자).
  홈의 `~/.tossinvest`, `~/.krx`, `~/.dart`, `~/.kis`, `~/.telegram` 에 평문으로 저장되고(가능하면 0600), 토큰도 거기 쌓인다. `make uninstall` 은 이 파일들을 지우지 않는다.
- **trader-kr-broker** 는 한국투자증권 **모의투자** 서버로만 주문한다. 그래도 스크립트의 승인 기록은 고칠 수 있는 로컬 파일이라 강제력이 없다.
  `broker.py place` 와 `flatten` 을 하네스의 항상 허용 목록에 넣지 않는다. 손절은 `watch` 가 돌고 있을 때만 지켜진다.
  주문 요청의 응답을 받지 못하면 기록이 남지 않는다. 다시 보내기 전에 증권사 화면에서 확인한다(중복 주문 위험).
- **trader-kr-invest**: `forward update --name` 은 이름을 검사하지 않아 `../` 로 폴더 밖에 쓸 수 있다. 파일 이름만 준다.
- **trader-kr-risk**: `--now` 나 `--status` 로 시험할 때는 `--no-write` 를 붙인다. 없으면 그 결과가 진짜 PASS 로 저장된다.
- **trader-kr-journal** 은 토스증권 실계좌의 보유 주식과 주문 내역을 읽는다(읽기만). 그 내용은 에이전트 대화에 나온다.
- **trader-kr-notes** 의 `tg send` 는 입력한 글을 텔레그램으로 바로 보낸다.

## 하네스별 사용법과 제한

설치 CLI 는 네 하네스(claude-code, codex, opencode, hermes-agent)의 설치 경로를 지원하지만,
각 스킬이 그 하네스에서 실제로 잘 동작하는지는 보장하지 않는다. 하네스 실행 호환성은 전부 **미검증**이다.

- 공통: 설치 후 하네스를 재시작하면 스킬이 로드된다. Python 3 이 필요하고 외부 패키지는 없다 (trader-pelosi 는 `pdftotext` 가 있으면 사용).
- `SKILL.md` 의 명령은 `${CLAUDE_SKILL_DIR}` 를 쓴다. 이 변수를 채우지 않는 하네스에서는 설치 폴더 경로로 바꿔 실행한다.
- 항목별 상세는 `skills.json` 의 `review.notes` 와 `compat`, 설치 검증 기록은 [docs/compatibility.md](docs/compatibility.md).

## 개발

```bash
make test                 # = npm test, 오프라인 (가짜 gh / skills CLI, 로컬 bare git repo)
E2E=1 npm test            # 실제 skills@1.10.0 + 실제 fork, 격리 HOME (설치 + 제거 + krcommon 데모 실행)
make check                # 네트워크: 각 SHA 의 SKILL.md/LICENSE 확인
```

테스트용 주입: `FINANCIAL_SKILLS_MANIFEST`, `FINANCIAL_SKILLS_GIT`, `FINANCIAL_SKILLS_GH`, `FINANCIAL_SKILLS_CLI`.
CI 는 오프라인 테스트와 매니페스트 형식 검사만 한다. fork 갱신이나 스킬 설치는 하지 않는다.
