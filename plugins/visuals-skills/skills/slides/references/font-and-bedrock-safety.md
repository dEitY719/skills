# Fonts and Safe Delivery

Two independent rules that both exist because a presentation deck is a *large*
single file. This reference is self-contained on purpose — do not rely on
another skill's copy of it.

---

## 1. Fonts: local only

Use a system font stack such as `system-ui, sans-serif`. Do not load CDN fonts or other external resources. Citation links are references, not loaded dependencies. There is no `--offline-font` flag: all decks work offline by default.

---

## 2. Safe delivery: one Write, zero HTML in chat

A presentation deck is routinely 1500–3500 lines. Emitting any of it into the
assistant message risks aborting the turn with:

```
API Error: Truncated event message received.
```

on AWS Bedrock (which is how this repo's corporate machine runs Claude
Code). The public Anthropic API is more lenient, but the rules below cost
nothing there and make every run faster, so they apply unconditionally.

### Hard rules

1. **One `Write` call writes the entire `.html` file.** `Write` overwrites,
   so a second `Write` to the same path destroys the first. Create with
   `Write`, refine with `Edit`.
2. **Never echo the HTML body into the response.** Not the full file, not a
   preview, not the `<head>`, not a 20-line teaser of the `<style>` block,
   not "here's what it'll look like before I write it".
3. **Final message = summary + `file://` URL + open-command line.** No code
   blocks of markup.
4. **Status lines between steps stay terse.** "Outlining", "Writing deck" —
   one short line each. Do not draft HTML in chat as a thinking aid.
5. **Open with `xdg-open` (Linux/WSL) or `open` (macOS) — never `wslview`.**
   `wslview` frequently errors on HTML files. This is the one detail of the
   rule that has drifted before, which is why it lives here in the owner
   document and not only in `SKILL.md`.

### Size-aware strategy

| Estimated output | Behavior |
|---|---|
| < 400 lines | Single `Write`, no inline echo. |
| >= 400 lines | Single `Write`, no inline echo — **mandatory**. Truncation risk dominates here. |
| >= 1000 lines | Single `Write` for the chrome + slide shells, then targeted `Edit` calls to fill long inline blocks. Never a second `Write` to the same path. |

Most decks from a real document land in the >= 1000 row. Seed the skeleton
with unique anchors that `Edit` can match unambiguously:

```html
<!-- DATA:slide-roadmap-track -->
<!-- DATA:slide-anatomy-stack -->
```

A bare `<!-- TODO -->` is not unique enough and breaks `Edit`'s uniqueness
check.

### If the user asks "show me what you made"

Reply with a **structural summary** — the slide list with ids and labels,
which archetype each uses, what was cut — not the markup. Offer to open it
or screenshot it instead.

### If a turn does abort with a truncation error

Do not retry the same way; the next turn truncates at the same point.
Acknowledge in one line, then deliver the file with a single `Write`
(plus `Edit` fills) and finish with summary + URL only.
