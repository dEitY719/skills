> 개발은 dEitY719/skills (`plugins/visuals-skills/`)에서 합니다. 이 저장소는 배포용 읽기 전용 미러입니다.

# visuals-skills

Five skills for turning content into something you can show — a self-contained
HTML deck or dashboard, a presentation deck built from a Markdown report, an
Excalidraw architecture diagram, a picture comment that explains a PR or
issue, or picture sheets that explain a skill. Packaged as a single plugin named `visuals`,
installable on six coding-agent harnesses.

## Skills

| Skill | Invoke | What it does |
|-------|--------|--------------|
| `visualize` | `/visuals:visualize [<file-or-content>]` | Writes one self-contained HTML file — deck, dashboard, infographic, poster, flowchart, timeline, carousel. Starts from a fixed skeleton and a design system, never from a blank page. The general-purpose default. |
| `slides` | `/visuals:slides <input.md> [--detail] [--outline-only]` | Turns one Markdown document into a 1280×720 HTML presentation with controls, a contents menu, progress, and print support. Prints its slide outline before writing anything. |
| `excalidraw-diagram` | `/visuals:excalidraw-diagram <topic-or-spec>` | Generates `.excalidraw` JSON that argues visually rather than labelling boxes, renders it to PNG, looks at the render, and fixes it against a 23-item checklist before delivering. |
| `eli5-comment` | `/visuals:eli5-comment <PR or issue number>` | Explains a PR, issue, or parent issue as 1200px picture sheets — marked screenshots, before/after backend flows, what was checked, what to decide at review — pushes them to a `pr-assets/*` branch and posts one GitHub comment, after you confirm. Needs `gh`, Python 3, Node 18+ and `playwright`. |
| `skill-explainer` | `/visuals:skill-explainer <skill-name or plugin-name>` | Explains a skill as two 1200px PNGs: what it decides, with exact values quoted from its source, and a before/after mockup labelled as a made-up example. A plugin name does every skill in it, in parallel from four skills up, and can then publish the set after you confirm: PNGs merged into the plugin's mirror repo, one issue with a comment per skill in the monorepo. Runs `eli5-comment`'s scripts, so it needs Python 3, Node 18+ and `playwright`, plus `gh` and git 2.38+ to publish. |

Pick by deliverable, not by topic: `.excalidraw` file -> `excalidraw-diagram`;
Markdown in and a presentation deck out -> `slides`; a picture comment on a
PR or issue -> `eli5-comment`; picture sheets about a skill or plugin ->
`skill-explainer`; everything else visual -> `visualize`.

### Visual guides and worked examples (GitHub Pages)

- `visualize` — [visual guide](https://deity719.github.io/visuals-skills/skill-guides/visualize.html) · [usage example](https://deity719.github.io/visuals-skills/skill-output/visualize-usage.html) (Markdown to HTML output)
- `slides` — [visual guide](https://deity719.github.io/visuals-skills/skill-guides/slides.html) · [usage example](https://deity719.github.io/visuals-skills/skill-output/slides-usage.html) (Markdown to presentation deck)
- `excalidraw-diagram` — [visual guide](https://deity719.github.io/visuals-skills/skill-guides/excalidraw-diagram.html) · [usage example](https://deity719.github.io/visuals-skills/skill-output/excalidraw-diagram-usage.html) (prompt to diagram)
- `eli5-comment` — [visual guide](https://deity719.github.io/visuals-skills/skill-guides/eli5-comment.html) · [usage example](https://deity719.github.io/visuals-skills/skill-output/eli5-comment-usage.html) (spec to picture sheets for a PR comment)
- `skill-explainer` — [visual guide](https://deity719.github.io/visuals-skills/skill-guides/skill-explainer.html) · [usage example](https://deity719.github.io/visuals-skills/skill-output/skill-explainer-usage.html) (one skill to two picture sheets)

Both trees are in the repo — [`docs/skill-guides/`](docs/skill-guides) holds the
rendered skill references, and [`docs/skill-output/`](docs/skill-output) keeps
each usage example's Markdown source beside its rendered page.

`excalidraw-diagram` also has its own
[README](skills/excalidraw-diagram/README.md) covering VSCode setup and the
render pipeline.

## Install

### Claude Code

```
/plugin marketplace add dEitY719/visuals-skills
/plugin install visuals@visuals-skills
```

### Codex

```
codex plugin install dEitY719/visuals-skills
```

### Kimi CLI

```
kimi plugin install dEitY719/visuals-skills
```

### Hermes Agent

```
hermes plugins install dEitY719/visuals-skills
```

### OpenCode

See [`.opencode/INSTALL.md`](.opencode/INSTALL.md).

### Gemini CLI / Antigravity

```
gemini extensions install https://github.com/dEitY719/visuals-skills
```

Antigravity (`agy`) shares `~/.gemini`, so it inherits the install.

### From the shell (npx)

```
npx skills add https://github.com/dEitY719/visuals-skills
```

## Harness support

These skills are written in Claude Code's vocabulary, but they lean on very
little that is Claude-Code-specific: they read files, write one output file, and
run a shell command. The per-harness tool mappings live in the sibling repo
[`dEitY719/harness-skills`](https://github.com/dEitY719/harness-skills/tree/main/references);
read the one file for the harness you are on.

| Skill | Claude Code | Codex | Kimi | Gemini / Antigravity | Hermes | OpenCode |
|-------|:-----------:|:-----:|:----:|:--------------------:|:------:|:--------:|
| `visualize` | full | full | full | full | full | full |
| `slides` | full | full | full | full | full | full |
| `excalidraw-diagram` | full | needs image read-back | needs image read-back | needs image read-back | needs image read-back | needs image read-back |
| `eli5-comment` | full | needs image read-back | needs image read-back | needs image read-back | needs image read-back | needs image read-back |
| `skill-explainer` | full | needs image read-back | needs image read-back | needs image read-back | needs image read-back | needs image read-back |

*needs image read-back* — Step 3 renders the diagram to PNG and then *looks at
it* to catch overlapping text and misaligned arrows. A harness that cannot read
an image back still produces the `.excalidraw` and the PNG, but must report the
visual audit as skipped rather than claiming 23/23 quality items passed. That
step also needs `uv` and a Playwright Chromium on the machine. `eli5-comment`
and `skill-explainer` look at their PNG sheets the same way; without image
read-back they report that check as skipped. `skill-explainer` also uses
subagents for a plugin with four or more skills; without them it makes the
skills one after another.

Auto-open (`xdg-open` / `open`) is a no-op in a headless session; the skills
report the `file://` path instead.

## Layout

Manifests live at the repo root and all point at one flat `skills/` directory:

```
.
├── skills/{visualize,slides,excalidraw-diagram,eli5-comment,skill-explainer}/
│   ├── SKILL.md
│   ├── references/
│   ├── examples/ · evals/
│   └── scripts/ · tests/                         (eli5-comment)
├── docs/                                        GitHub Pages guides + samples
├── .claude-plugin/{marketplace,plugin}.json     Claude Code
├── .codex-plugin/plugin.json                    Codex
├── .kimi-plugin/plugin.json                     Kimi CLI
├── .hermes-plugin/{plugin.yaml,__init__.py}     Hermes Agent
├── .opencode/plugins/visuals.js + INSTALL.md    OpenCode
├── .agents/plugins/marketplace.json             Antigravity
├── gemini-extension.json + GEMINI.md            Gemini CLI
├── package.json
├── CLAUDE.md · AGENTS.md -> CLAUDE.md
└── LICENSE
```

Only Claude Code understands a nested `plugins/<name>/skills/` layout. The other
five harnesses resolve manifests at the repo root and a skills tree at
`./skills/`, so this repo keeps everything flat — the nested layout it shipped
with through v0.4.0 is gone. See [`CLAUDE.md`](CLAUDE.md) for the full rationale
and contribution rules.

The `.kimi-plugin/` manifest is pre-provisioned: Kimi CLI is not installed on the
maintainer's machines yet, and shipping the manifest now costs nothing and saves
a migration later.

## CI

Checks run in the development monorepo `dEitY719/skills` (`.github/workflows/`, per-plugin
settings in `.github/plugins/`): skill checks, `tests/*.sh` and `tests/bats/`.

## Provenance

These skills were extracted from
[`dEitY719/dotfiles`](https://github.com/dEitY719/dotfiles)
(`claude/skills/devx-*`) as a
content snapshot — no history rewriting. The source commit SHA is recorded in
this repo's conversion commit message. The `devx-` prefix is dropped here
because the plugin namespace (`visuals:`) now supplies it. The dotfiles copies
stay in place until Phase 4 of that repo's migration plan.

`visualize` and `excalidraw-diagram` originate upstream — `visualize` by
careerhackeralex, `excalidraw-diagram` by
[coleam00](https://github.com/coleam00/excalidraw-diagram-skill);
`slides` and `skill-explainer` were written by [@dEitY719](https://github.com/dEitY719);
`eli5-comment` is adapted, with permission, from a skill by junyung.ahn
(renamed, made path-portable, and given public-repo rules for this repo).
The manifests carry only `author: dEitY719` (the packager) and `license: MIT`,
because Claude Code's manifest schema rejects any other top-level field, so
this section is where upstream authorship is recorded.

This is Phase 1 of the dotfiles #1410 migration; `packaging-skills` was Phase 0
and `harness-skills` is its sibling in this phase.

## License

MIT. See [LICENSE](LICENSE).
