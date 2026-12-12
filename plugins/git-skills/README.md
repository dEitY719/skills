> 개발은 dEitY719/skills (`plugins/git-skills/`)에서 합니다. 이 저장소는 배포용 읽기 전용 미러입니다.

# git-skills

> 에이전트 스킬 마켓플레이스 repo. `git` 플러그인 하나가 아래 스킬들을 번들합니다.

## 설치

Claude Code:

```
/plugin marketplace add dEitY719/git-skills
/plugin install git@git-skills
```

다른 하네스(Codex / Kimi / Hermes / OpenCode / Antigravity / Gemini CLI)는 각자의
플러그인 설치 경로를 씁니다. 매니페스트는 모두 repo 루트에 있습니다.

npx skills (여러 하네스가 symlink 로 같은 스킬을 공유):

```bash
npx skills add dEitY719/git-skills
```

## 스킬 목록

| 스킬 | 설명 | 가이드 / 사용 예시 |
|------|------|--------------------|
| `sync-conflict` | `git sync` 병합 충돌을 해결하고 sync 를 완료한 뒤, 근본원인을 회고해 재발 방지 이슈를 등록합니다 | [guide](docs/skill-guides/sync-conflict.html) · [usage](docs/skill-output/sync-conflict-usage.md) |

> 가이드/사용 예시 링크는 `docs/skill-guides/`, `docs/skill-output/` 의 문서를
> 가리킵니다 (생성 시 placeholder, 이후 `/visuals:visualize` 로 채웁니다).

## 구조

1 repo = 1 plugin. 매니페스트는 루트, 스킬은 평면 `skills/` 하나입니다.

```
.
├── .claude-plugin/{marketplace,plugin}.json   Claude Code
├── .codex-plugin/plugin.json                  Codex
├── .kimi-plugin/plugin.json                   Kimi CLI
├── .hermes-plugin/{plugin.yaml,__init__.py}   Hermes Agent
├── .opencode/plugins/git.js                   OpenCode
├── .agents/plugins/marketplace.json           Antigravity
├── gemini-extension.json + GEMINI.md          Gemini CLI
├── skills/sync-conflict/SKILL.md              스킬 본체
├── docs/skill-guides/ · docs/skill-output/
└── README.md
```

## License

MIT © 2026 dEitY719
