# scaffold-repo 사용 결과

> **한 줄 요약** — 스킬 원본 디렉터리와 새 repo 이름을 받아 모노레포 안에 분리형 골든 구조(루트 매니페스트 + 평면 `skills/`)의
> 플러그인을 추가하는 계획을 산출합니다.

```
스킬 원본 (skills/)  ──▶  /packaging:scaffold-repo --dry-run  ──▶  [PLAN] 블록
```

## 1. 실행한 명령

```
범용:  /packaging:scaffold-repo <repo-name> [skill ...] --src <path> [--monorepo <path>] [--dry-run]
이번:  /packaging:scaffold-repo demo-skills structure-check \
         --src skills --monorepo <mono-copy> --owner dEitY719 --host github.com --dry-run
```

## 2. 입력

`skills/structure-check/` — 이 repo 의 스킬 디렉터리 1개를 `--src skills` 트리에서
복사 대상으로 지정. Step 1 검증은 `src exists: yes`, `monorepo: <mono-copy>`,
`plugin/config collision: none-ok` 으로 통과.

## 3. 결과

Step 2 에서 `[PLAN]` 이 출력되고 `--dry-run` 이라 그 자리에서 정지했다.

```
[PLAN] packaging:scaffold-repo
  Repo name   : demo-skills
  Plugin key  : demo
  Monorepo    : <mono-copy>
  Plugin dir  : plugins/demo-skills/
  CI config   : .github/plugins/demo-skills.json
  Skills to copy (1):
    skills/structure-check  -> skills/structure-check
  Mirror repo : github.com/dEitY719/demo-skills (created empty)
  Dry-run     : on
```

파일은 생성되지 않았고 커밋, `gh repo create`, `MIRROR_ALLOWLIST` 변경은 호출되지 않았다.

스킬 설명서: [scaffold-repo.html](../skill-guides/scaffold-repo.html)