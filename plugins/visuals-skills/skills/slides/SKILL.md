---
name: slides
description: >-
  Convert one Markdown document into a self-contained 1280×720 HTML presentation.
  Use /visuals:slides for a presentation deck; --detail preserves all source information.
disable-model-invocation: true
license: MIT
allowed-tools: Bash, Read, Edit, Write, Grep, Glob
metadata:
  version: 0.1.0
  category: document-creation
---

# visuals:slides — Markdown to presentation

## Help

If arg #1 is `-h`, `--help`, or `help`, read `references/help.md` and output it verbatim, then stop. No other file reads or writes.

## 1. Parse and read

Usage: `/visuals:slides <input.md> [--detail] [--out <path>] [--outline-only] [--lang <code>] [--no-open]`. See `references/help.md` for details. Require exactly one readable Markdown input; default output is its basename with `.html`. Report an overwrite.

Read the entire source before outlining. Apply `references/slide-curation.md`: default mode selects and summarizes; `--detail` preserves every source fact and its evidence, using as many slides as needed. Do not invent facts. Keep paragraph citations in a source strip and preserve matrix content. Print the slide outline with source line ranges and mechanically verify those ranges before writing; `--outline-only` stops there.

## 2. Build and verify

Copy `references/deck-skeleton.md` and fill its tokens. Preserve its inline controls, print styles and numeric hash navigation. Make every slide a unique `<section class="slide">` with a heading; use fixed 1280×720 canvas, local fonts, no external resource URLs, and no viewport units in slide content. Divide overflowing content across slides. See `references/checklist.md` and `references/font-and-bedrock-safety.md`.

Write the complete output in exactly one `Write` call; refine with `Edit` if necessary. Never echo generated HTML into chat. Run `bash "$_skill/lib/vendor/verify-html.sh" --profile deck <out>.html` using the guarded skill root in `references/checklist.md`. Fix every failure. Also run `node "$_skill/lib/vendor/render-check.mjs" --profile deck <out>.html`; report any unavailable check as skipped. Review the remaining checklist items and open the output unless `--no-open`.

Report `[OK] visuals:slides slides=<n> out=<path>` and `file://<absolute-path>`, followed by slide IDs and cuts (or the detail coverage audit). On failure report `[FAIL] visuals:slides step=<n> detail=<reason>` and stop. Next: review the deck, or rerun with `--outline-only` to adjust its outline.

## Related Skills

`visuals:visualize` — dashboards, infographics, posters, and other visual HTML · `visuals:excalidraw-diagram` — editable architecture or concept diagrams · `visuals:eli5-comment` — picture sheets posted as a PR or issue comment · `visuals:skill-explainer` — local PNG sheets that explain a skill or plugin.
