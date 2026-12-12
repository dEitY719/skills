# scaffold-repo

**산출물** — 스킬 모노레포 안의 새 `<domain>-skills` 플러그인 한 벌.
`<mono>/plugins/<repo-name>/` (루트 매니페스트 7개 harness + 평면 `skills/<name>/`,
README, LICENSE, `.gitignore` — `.github/` 없음, `git init` 없음)과
`<mono>/.github/plugins/<repo-name>.json` CI 설정, 그리고 비어 있는 공개 미러 repo.
미러의 첫 커밋은 모노레포 release 가 올린다.

## 언제 쓰고, 언제 안 쓰는가

| 상황 | 쓸 스킬 |
|---|---|
| 플러그인이 아직 **없다**. 흩어진 스킬을 묶어 새로 만든다 | `scaffold-repo` |
| 외부 repo 가 github.com 에는 **있는데 GHES 에는 없다** | `mirror-repo` |
| repo 는 있는데 **이름**이 컨벤션에 안 맞는다 | `rename-repo` |
| repo 는 있는데 **구조**가 표준에서 벗어났는지 알고 싶다 | `structure-check` |
| 그 구조를 실제로 **고친다** | `structure-refactor` |

`scaffold-repo` 는 신규 플러그인 전용이다. `plugins/<repo-name>` 이나 그 CI 설정이
이미 있으면 덮어쓰지 않고 중단한다 — 멱등하지 않다.

## 호출 형식

```
/packaging:scaffold-repo <repo-name> [skill ...] --src <path> [--monorepo <path>]
                  [--host <host>] [--owner <owner>] [--plugin <name>] [--dry-run]
/packaging:scaffold-repo help
```

| 인자 / 플래그 | 의미 | 기본값 |
|---|---|---|
| `<repo-name>` | `<domain>-skills` 형식 플러그인(미러 repo) 이름 (필수). `-skills` 접미어가 없으면 자동으로 붙이고 알려 준다. `claude-plugin-` prefix 는 pre-#1410 옛 규칙이라 거부한다 | — |
| `[skill ...]` | 복사할 스킬 디렉터리 이름들 | 대화에서 추론, 안 되면 질문 |
| `--src <path>` | 스킬 원본 디렉터리 (**필수** — 기본값 없음) | — |
| `--monorepo <path>` | 플러그인을 추가할 모노레포 체크아웃 | 현재 git toplevel → `~/para/project/skills` → `~/para/project/skills-monorepo` 중 모노레포인 첫 번째 |
| `--host <host>` | GitHub 호스트 (GHES 지원) | `github.com` |
| `--owner <owner>` | GitHub owner | `dEitY719` |
| `--plugin <name>` | 내부 plugin key | `<repo-name>` 에서 `-skills` 를 뗀 부분 |
| `--dry-run` | 계획만 출력, 아무것도 쓰지 않음 | off |

모노레포 판정 기준: `.github/plugins/` 와 `scripts/release.sh` 가 둘 다 있는 디렉터리.
하나도 없으면 아무것도 쓰지 않고 중단한다.

## 동작 단계

1. 인자 검증 — `-skills` 접미어 보정, `claude-plugin-` prefix 거부, 소문자-하이픈 강제, `--src` 누락 / 모노레포 없음 / 플러그인·CI 설정 중복 시 중단
2. `[PLAN]` 블록 출력 (항상). `--dry-run` 이면 여기서 정지
3. `plugins/<repo-name>/` 분리형 골든 구조 + 매니페스트 + `.github/plugins/<repo-name>.json` 생성
4. 스킬 복사 — `cp -r`, 원본은 읽기 전용
5. CLAUDE.md / GEMINI.md / README 등 문서 작성 (README 첫 줄은 미러 안내문)
6. `packaging:structure-check --single` 로 M1-M11 PASS 확인 후 모노레포의 새 브랜치에 커밋 (PR 은 평소대로)
7. `gh auth status` 후 **사용자 확인**을 받고 빈 공개 미러 repo 를 `gh repo create` (push 하지 않음)
8. PR 이 main 에 머지된 뒤 **사용자 확인**을 받고 repo 변수 `MIRROR_ALLOWLIST` 에 이름 추가 — 다음 release 가 미러에 게시

## 주의사항 / 제약

- **원본은 복사 전용.** `--src` 를 수정 / 이동 / 삭제 / 심볼릭 링크 하지 않는다.
- **멱등하지 않다.** 플러그인 디렉터리나 CI 설정이 이미 있으면 무조건 중단한다.
- 플러그인 안에는 `.github/` 를 만들지 않는다 — CI 는 모노레포 루트에만 있다.
- 스킬 복사는 부모 `skills/` 디렉터리를 대상으로 한다. `skills/<skill>` 을
  대상으로 잡으면 `skills/<skill>/<skill>/` 로 중첩된다.
- 7단계(repo 생성)와 8단계(allowlist 변경)는 외부에 영향을 주므로 각각 확인을 받는다.
  미러에는 직접 push 하지 않고, `git push --force` 는 절대 쓰지 않는다.
- 하드 중단 지점 — 1단계 검증 실패, 4단계 frontmatter 위반, 7단계 `gh auth status`
  실패. 나머지는 부분 정리 없이 크게 실패한다.
