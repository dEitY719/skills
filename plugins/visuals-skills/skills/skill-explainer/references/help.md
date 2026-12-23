# visuals:skill-explainer

스킬 하나, 또는 플러그인의 모든 스킬을 스킬당 PNG 2장(설명 장 · 전·후 예제 장)으로 설명한다.
로컬 PNG까지만 만든다. GitHub에 올리지 않는다.

## Usage

```
/visuals:skill-explainer <skill-name> [--out <dir>]
/visuals:skill-explainer <plugin-name> [--out <dir>]
/visuals:skill-explainer -h | --help | help
```

| Option | Description | Default |
|--------|-------------|---------|
| `<skill-name>` | 스킬 이름, `<plugin>:<skill>`, 또는 스킬 폴더 경로. PNG 2장 | - |
| `<plugin-name>` | 플러그인 이름 또는 플러그인 폴더 경로. 스킬마다 PNG 2장, 4개 이상이면 병렬 | - |
| `--out <dir>` | 출력 폴더 | 저장소 밖 임시 폴더 |
| `-h`, `--help`, `help` | 이 도움말을 출력하고 멈춘다 | - |

대상을 주지 않으면 어떤 스킬인지 묻는다.

## Usage examples

```
/visuals:skill-explainer slides
/visuals:skill-explainer visuals:slides --out ~/Downloads/slides-sheets
/visuals:skill-explainer visuals
```

## 결과

```
<out>/<skill>/<skill>-explain.png    설명 장
<out>/<skill>/<skill>-compare.png    전·후 예제 장 (가상 예제)
```

## 필요한 것

Python 3, Node 18+, `playwright`(Chromium), 같은 플러그인의 `eli5-comment` 스킬.
