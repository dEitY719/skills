# Presentation checklist

Locate the installed skill without falling back to the current working directory:

```sh
if [ -n "${CLAUDE_PLUGIN_ROOT:-}" ]; then _skill="$CLAUDE_PLUGIN_ROOT/skills/slides"; else _skill="${HERMES_SKILL_DIR:-}"; fi
[ -n "$_skill" ] && [ -f "$_skill/lib/vendor/verify-html.sh" ] || { printf '[FAIL] skill dir unresolved; set CLAUDE_PLUGIN_ROOT or HERMES_SKILL_DIR\n'; exit 1; }
```

- Exactly one `section.slide` per slide, each with a unique ID and a heading; 1280×720 canvas, no overflowing content.
- Keep keyboard and button navigation, contents, progress, numeric hash, scaling, and one-slide-per-page print from the skeleton. Content clicks never navigate.
- No external resources, including fonts, scripts, styles, images, and CSS imports. Citation links may point to their original sources.
- Use local fonts and legible 56–72px headings, 22–28px body text and 64–96px inset; no viewport units in slide content.
- Check source ranges mechanically; retain source strips and accessible matrix data. Do not invent facts.
- In detail mode audit every source fact and its evidence against the deck, adding slides as necessary.
- Run the static verifier and optional browser render verifier, review slides visually, and report skipped checks.
- Follow `font-and-bedrock-safety.md` for the single-write and no-chat-echo contract.
