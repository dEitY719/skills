# visuals — skill index

Five skills for turning content into something you can show. Each lives in this
extension's `skills/` directory. They are task-triggered: load the one that
matches the deliverable by reading its `SKILL.md`, then follow it. Do not load
all five.

| Skill | Read | Use when |
|-------|------|----------|
| `visualize` | `@./skills/visualize/SKILL.md` | The deliverable is a single self-contained HTML file — deck, dashboard, infographic, poster, flowchart, timeline, carousel. The default choice. |
| `slides` | `@./skills/slides/SKILL.md` | The input is one Markdown file and the deliverable is a presentation deck for leadership review. Narrower than `visualize`, and it owns the presentation deck. |
| `excalidraw-diagram` | `@./skills/excalidraw-diagram/SKILL.md` | The deliverable is an `.excalidraw` file — an architecture or concept diagram meant to be edited afterwards — not HTML. |
| `eli5-comment` | `@./skills/eli5-comment/SKILL.md` | The deliverable is a GitHub comment on a PR, issue, or parent issue that explains the change in 1200px picture sheets. |
| `skill-explainer` | `@./skills/skill-explainer/SKILL.md` | The deliverable is PNG sheets that explain a skill, or every skill in a plugin — two per skill. A plugin's set can be published to GitHub after the user confirms. |

Each skill's `references/` directory holds the detail it loads on demand;
`SKILL.md` says which file to read and when. Do not read `references/` files up
front — `visualize` alone has seventeen.

## Choosing between them

- Markdown file in, fixed-canvas presentation out -> `slides`.
- `.excalidraw` out -> `excalidraw-diagram`.
- A picture comment on a PR or issue -> `eli5-comment`.
- Picture sheets about a skill or plugin -> `skill-explainer`.
- Everything else visual -> `visualize`.

`visualize` will recommend a format when the user did not name one. Let it ask
rather than guessing.

## Tool mapping for Gemini CLI

The skills speak in actions. On Gemini CLI these resolve to:

- "Read a file" -> `read_file` / `read_many_files`
- "Create a file" / "edit a file" -> `write_file`, `replace`
- "Run a shell command" -> `run_shell_command`
- "Search file contents" -> `grep_search`
- "Find files by name" -> `glob`
- "Create a todo" -> `write_todos`
- "Ask the user" -> `ask_user`
- "Dispatch a subagent" -> `invoke_agent` with `agent_name: "generalist"`

The full mapping, including every capability gap and its workaround, lives in
the sibling repo `dEitY719/harness-skills` at
[`references/gemini-tools.md`](https://github.com/dEitY719/harness-skills/blob/main/references/gemini-tools.md).
Read it when a skill names a tool you do not recognise. On Antigravity read
[`references/antigravity-tools.md`](https://github.com/dEitY719/harness-skills/blob/main/references/antigravity-tools.md)
instead — `agy` shares `~/.gemini` but not Gemini CLI's tool names.

## Capability gaps on Gemini CLI

- **Image read-back.** `excalidraw-diagram` Step 5 renders the diagram to PNG
  and then *looks at it* to catch overlapping text and misaligned arrows. If the
  session cannot read the rendered image, run the render for the artifact but
  report the visual audit as skipped — never claim 23/23 quality items passed
  without having seen the PNG.
- **`${CLAUDE_PLUGIN_ROOT}` is not set.** It is a Claude Code variable. Every skill command that uses it (`excalidraw-diagram`'s render command, both HTML skills' vendored `lib/vendor/verify-html.sh` call, `eli5-comment`'s and `skill-explainer`'s script calls) resolves the skill directory from `CLAUDE_PLUGIN_ROOT`, else `HERMES_SKILL_DIR`, and prints `[FAIL] skill dir unresolved` otherwise — export `CLAUDE_PLUGIN_ROOT` as the directory this plugin was installed into (the one holding `skills/`) before running it.
- **Renderer prerequisites.** That same step shells out to
  `uv run python render_excalidraw.py`, which needs `uv` and a Playwright
  Chromium. Without them, emit `[FAIL] visuals:excalidraw-diagram` at Step 5
  rather than delivering an unvalidated diagram.
- **Render check prerequisites.** The optional render check (`lib/vendor/render-check.mjs`, after `verify-html.sh`) needs Node 18+, a global `playwright` and its Chromium. It never installs them. Exit 3 means it skipped every check (missing or unlaunchable Chromium, or an external resource that could not be fetched): tell the user the render check was skipped, pass on its `[MISSING]` / `[SKIP] network` lines exactly, and continue. Exit 1 is a `[FAIL]` to fix and re-run. Certificate checks stay on unless the user sets `RENDER_CHECK_IGNORE_HTTPS_ERRORS=1`. Delivery is never blocked by it.
- **`eli5-comment` prerequisites.** `visuals:eli5-comment` writes one HTML file plus one PNG per sheet into a temporary folder outside the target repo. It needs `gh`, Python 3, Node 18+ and `playwright` with a Chromium; `render_png.mjs` exits 3 and prints npm install steps when playwright or Chromium is missing. It pushes images to a `pr-assets/*` branch and posts the comment only after the user confirms. If image reading is unavailable, say the visual check of the PNGs was skipped.
- **`skill-explainer` prerequisites.** `visuals:skill-explainer` runs `eli5-comment`'s scripts, so it needs the same tools. For a whole plugin it can also publish: after one confirmation it pushes the PNGs to the plugin's mirror repo, merges them into `main` with a merge commit, and posts one issue with a comment per skill in the monorepo; that part needs `gh` and git 2.38+. For a plugin with four or more skills it dispatches subagents (`invoke_agent`); if that is unavailable, make the skills one after another and say so.
- **Auto-open.** `visualize` and `slides` end by opening the file
  (`xdg-open` on Linux/WSL, `open` on macOS). In a headless session that is a
  no-op; report the `file://` path instead.

## Safety rules

- **One `write_file` call per output file, and never echo the generated HTML or
  `.excalidraw` JSON into chat.** Summary plus `file://` path only. Streaming a
  large generated file back is what truncates the turn — see
  `@./skills/visualize/references/bedrock-safe-write.md`.
- **Never invent data.** Charts, figures, and timelines use the user's real
  content; placeholder numbers are a defect, not a draft.
- `visualize` asks before choosing a format when the user did not name one, and
  `slides` prints its slide outline before writing any HTML. Use
  `ask_user`; an auto-approve session setting is not the user's answer.
- `visualize`, `slides` and `excalidraw-diagram` write exactly one output file
  per run, at the path their `SKILL.md` derives; `eli5-comment` writes its sheets
  into a temporary folder and posts nothing without the user's confirmation;
  `skill-explainer` writes two PNGs per skill there, and publishes only a whole
  plugin's set, after the user confirms. Honour a user-specified path over the default.
