# packaging:structure-check — Report Template

Use this exact format when outputting the audit report.

### Example — mono (FAILs M11: 1 repo = 1 plugin, skills at root `skills/`)

```
claude-plugin structure check — <repo-path>
  mode: mono (source "./plugins/..")   plugins: <p1> / <p2>   skills: <count>   (git: yes|no)

[필수]
 PASS  M1 .claude-plugin/marketplace.json (유효)
 PASS  M2 plugins/ — 1 plugin (visuals)
 FAIL  M3 plugins/visuals/.claude-plugin/plugin.json 없음
 FAIL  M4 plugins/visuals/skills/visualize/SKILL.md 없음
 PASS  M5 docs/skill-guides/, docs/skill-output/
 PASS  M6 README.md
 FAIL  M7 plugins[].source 누락 (visuals — 상위 source 상속 불가, install 실패)
 PASS  M8 source shape 유효
 PASS  M9 plugins/visuals/ 실재
 N/A   M10 (plugin.json 없음 — M3 소관)
 FAIL  M11 mono — 루트 skills/ 로 이동 필요 (single 전환: source "./", plugins/visuals/skills → skills/)

[권장]
 WARN  R1 docs/skill-guides/visualize.html 없음
 N/A   R2 (스킬 없음 — 평가 대상 없음)
 PASS  R3 README.md 가 docs/ 로 링크 (Simple)
 PASS  R4 명명 일관성 (name: structure-check == 디렉터리명, bare)
 WARN  R5 README 에 excalidraw-diagram usage 링크 누락
 WARN  R6 marketplace.json 에 $schema 없음
 PASS  R7 description + plugins[].homepage
 N/A   R8 (README 에 marketplace add 예시 없음)
 PASS  R10 스킬 트리에 symlink 없음
 N/A   R11 (plugin root 1개 — 중복 불가)
 PASS  R12 harness manifest 3종 존재
 PASS  R13 name/version 일치 (.claude-plugin/plugin.json)
 PASS  R14 AGENTS.md -> CLAUDE.md

요약: FAIL (필수 4, 권장 3, N/A 4)
→ Fix: /packaging:structure-refactor <repo-path>  (먼저 dry-run, 이후 --apply)

(install/runtime disclaimer below — always appended, PASS included)
```

### Example — single (repo is one plugin)

```
claude-plugin structure check — <repo-path>
  mode: single (source "./")   plugins: . (root)   skills: 4   (git: yes)

[필수]
 PASS  M1 .claude-plugin/marketplace.json (유효, source "./")
 PASS  M2 root .claude-plugin/plugin.json (plugin root 1개)
 PASS  M3 .claude-plugin/plugin.json (유효)
 PASS  M4 skills/<s>/SKILL.md (4개 모두 name/description 보유)
 PASS  M5 docs/skill-guides/, docs/skill-output/
 PASS  M6 README.md
 PASS  M7 plugins[].source 존재 (source "./")
 PASS  M8 source shape 유효
 N/A   M9 (single — plugins/ 레이아웃 아님)
 PASS  M10 plugin.json 필드 스키마 준수 (미지원 필드 없음)
 PASS  M11 루트 skills/ (single)

[권장]
 PASS  R1 docs/skill-guides/<s>.html (4개 모두 존재)
 PASS  R2 docs/skill-output/<s>-usage.{html,md}
 PASS  R3 README.md 가 docs/ 로 링크 (Simple)
 PASS  R4 명명 일관성
 PASS  R5 README 가 스킬별 guide+usage 링크 보유
 PASS  R6 $schema 선언
 PASS  R7 description + homepage
 N/A   R8 (README 에 marketplace add 예시 없음)
 PASS  R10 스킬 트리에 symlink 없음
 N/A   R11 (plugin root 1개 — 중복 불가)
 PASS  R12 harness manifest 3종 존재
 PASS  R13 name/version 일치 (.claude-plugin/plugin.json)
 PASS  R14 AGENTS.md -> CLAUDE.md

요약: PASS — 표준 구조 준수
```

When the mode was inferred by the ambiguous fallback, append `, 추정` —
`mode: mono (추정)`.

## Layout rules

- One line per item: `<RESULT>  <ID> <subject> <note>`.
- `<RESULT>` is one of `PASS` / `WARN` / `FAIL` / `N/A` (uppercase),
  left-padded so the IDs align.
- `[필수]` block lists M1-M11 in order; `[권장]` block lists R1-R8, R10-R14 in order.
- R5 is per-skill: when more than one skill misses a link, emit one R5 line
  naming the first offender (or summarize `<n>개 스킬`); a clean repo → PASS,
  no skills → N/A.
- Header line names the **detected mode** (with the deciding signal:
  `source "./"`, `source "./plugins/.."`, or `추정`), the discovered
  plugins, and total skill count — proof the scan + mode detection were
  dynamic, not hard-coded. In `single` mode the plugins field is `. (root)`.

## Summary line

`요약: <VERDICT> (필수 <fail#>, 권장 <warn#>, N/A <na#>)`

- `<VERDICT>` and the counts are `lib/structure_check.sh`'s own `SUMMARY
  <verdict> fail=<n> warn=<n> na=<n>` line (its verdict rule: FAIL if any M
  failed; else WARN if any R warned; else PASS) — that script computes and
  owns this rule; this template only renders it, adjusted for R3 per
  SKILL.md Step 3 (R3 WARN → `warn#`+1, R3 N/A → `na#`+1, then re-derive
  `<VERDICT>` from the adjusted counts).
- Counts: `필수` = number of FAILs, `권장` = number of WARNs, `N/A` =
  number of N/A rows. Omit a count that is zero except keep `필수`/`권장`
  for readability.

## Next-action hint

Emit **only** when the verdict is FAIL or WARN:

`→ Fix: /packaging:structure-refactor <repo-path>  (먼저 dry-run, 이후 --apply)`

When the verdict is PASS, end with a single line and no hint:

`요약: PASS — 표준 구조 준수`

## Install/runtime disclaimer (always emit, dEitY719/dotfiles#1084)

Append this note to **every** report (PASS included) — a structure audit
cannot prove `/plugin install` or session-load success, and a prior PASS
already misled a real diagnosis (claude-plugin-jira#63):

```
※ 이 감사는 "구조" 만 검사한다. /plugin install 이 실패하거나 세션에
   스킬이 안 뜨는 경우, marketplace source 필드 (claude-plugin-jira#61
   스타일) 나 SKILL.md frontmatter 를 별도 확인하라.
   structure-check PASS ≠ install/runtime 성공.
※ plugin.json 은 최상위 필드도 스키마 검증 대상이다. skills 처럼 런타임이
   자동 스캔하는 폴더명과 이름이 같은 커스텀 필드를 넣으면 validation error
   로 플러그인 자체가 로드 실패한다 (M10 — claude-plugin-jira#65 스타일).
```
