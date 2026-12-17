# misc — 본문 템플릿 (fallback)

위 7종 (`feat` / `fix` / `refactor` / `perf` / `docs` / `test` /
`chore`) 어디에도 들어가지 않는 토론·조사·기록용 이슈에 사용한다.

## 타이틀

```
<한 줄 요약>
```

prefix 를 붙이지 않는 케이스 (Conventional Commits 타입을 적용하지
않음). 기존 `[Misc]` 대괄호 형식은 폐기.

## 본문 골격

```markdown
## Topic
<대화 주제>

## Summary
<논의된 내용 정리>

## Decisions
<도출된 결론>

## Notes
<추가 맥락·후속 작업·잔여 질문>
```

> 대상 저장소가 Issue Stage 계약을 선언했으면(Step 3 감지) `references/issue-stage-contract.md`
> 의 계약 섹션(`Scope`·`Budget`·`수용 기준`·`AC 확정 기록 (Ready)`)을 이 골격에 merge 한다. 미선언 저장소는 골격 그대로.

## 작성 노트

- 정확히 어느 카테고리인지 모호할 때만 misc 로 떨어진다. 추후
  대화에서 의도가 분명해지면 별도 이슈로 분리·재분류하는 것이
  바람직.
- 본 템플릿은 가벼운 기록용이므로 4개 섹션을 모두 채울 필요는 없다.
