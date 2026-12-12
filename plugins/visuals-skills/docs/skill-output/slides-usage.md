# slides 사용 예: 발표 덱 계약

## 요청과 원문

`skills/slides/evals/files/presentation-contract.md`를 `--detail` 방식으로 발표 자료로 정리했다. 원문에는 캔버스, 글꼴, ID, 키보드, 목차, 진행 표시, URL, 클릭, 인쇄에 관한 사실 10개와 각각의 근거가 있다.

## 구성

한 장에 한 가지 사실과 근거를 배치해 총 10장으로 나눴다. 원문에서 빠진 사실이나 근거는 없다. 결과는 [발표 덱](slides-deck.html)이다.

## 확인

`verify-html.sh --profile deck`은 8개 항목을 통과했다. `tests/slides-e2e.sh`는 원문 사실과 근거 10쌍을 대조하고 HTTP로 서빙한 덱을 640×360 iframe 미리보기에서 확인했다. `#5`를 지정하면 다섯 번째 장이 표시된다. `tests/scroll-deck-nav.sh`는 키보드, 버튼, 본문 클릭 동작을 확인한다.
