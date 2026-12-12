# visuals:slides — Help

Convert one Markdown document into a self-contained 1280×720 HTML presentation.

## Usage

```
/visuals:slides <input.md> [--detail] [--out <path>] [--outline-only] [--lang <code>] [--no-open]
/visuals:slides --help
```

Default mode curates a concise presentation; `--detail` preserves every fact and its evidence, dividing it across as many readable slides as needed. The outline identifies source line ranges and reports cuts before generation. `--outline-only` stops after the outline. `--out` sets the output path; otherwise the file is written alongside the input with an `.html` extension. `--lang` sets the document language; `--no-open` skips opening the result. `-h`, `--help`, and `help` print this help and stop.

Navigation uses arrow keys, Space, Page Up/Down, Home/End, visible buttons, and a contents selector. A numeric URL fragment opens that slide. The deck has local fonts and no external resource dependencies.

## Options

| Option | Description | Default |
|---|---|---|
| `--detail` | Preserve all facts and evidence | off |
| `--out <path>` | Output location | input basename with `.html` |
| `--outline-only` | Stop after the outline | off |
| `--lang <code>` | Document language | inferred |
| `--no-open` | Skip opening the output | off |
| `-h`, `--help`, `help` | Print help and stop | off |
