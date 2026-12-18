# ux-destructive-actions — full rules

First applied in dev-team-404/AgentToolbox#4017, which moved the delete family
plus bulk delete, API key revoke, ownership transfer, consent withdrawal, hard
merge, role change, archive and reset to long press, and kept the three exclude
cases.

## 1. Hold time

| Target | Hold |
|---|---|
| Single delete / discard | 1.5 s |
| Bulk delete | 2 s |

- Keep the value in one constant; call sites override it through a prop such as
  `holdMs`.
- Why not 2 s everywhere: on a screen with many delete buttons, 2 s per item
  becomes a chore. The longer hold is reserved for the bulk case, where the
  blast radius is larger.

## 2. Behavior

- While held, a fill across the button background or a ring shows progress.
  The action runs only when progress reaches the end.
- Release before the end, a pointer leaving the button, `pointercancel`, focus
  loss (`blur`), the page becoming hidden, or the dialog closing (Escape)
  cancels at once and resets progress to zero; clear the timer on unmount.
  Nothing partial happens.
- Touch pointers are captured implicitly, so `pointerleave` does not fire when a
  finger slides off: release the capture on `pointerdown`, or check the position
  on `pointermove`.
- The label names the method: "길게 눌러 삭제" / "Hold to delete". A hold that
  looks like a normal button reads as broken.
- Recommended structure: **keep the confirm dialog, change only its confirm
  button to hold**. The dialog's text about what is deleted and what follows
  survives, and the change stays small. Do not replace the dialog with a bare
  hold button on the list row.

## 3. Accessibility

- Keyboard: holding Space or Enter advances progress; releasing cancels. Only a
  fresh `keydown` starts a hold (ignore `event.repeat`), so a key still held
  from opening the dialog runs nothing and auto-repeat does not restart the
  timer. Call `preventDefault()` on those keys' `keydown`/`keyup`: a native
  button otherwise fires `click` on Enter (repeatedly while held) and on Space
  release, and the hold button must never act on `click`.
- Screen readers, voice control and switch access often send one instant
  `click` and cannot hold. Give them a path that does not depend on timing: a
  **separate**, labelled two-step control (first activation arms, a second,
  distinct activation runs; ignore `event.repeat` and disarm on blur), never a
  `click` handler on the hold button itself. Test it with a screen reader.
- `prefers-reduced-motion: reduce`: show progress as a number or text
  ("1.0 / 1.5 s") instead of an animated fill. The hold itself stays.
- Screen reader: the accessible name or description says the button needs a
  long press; progress and completion are announced through an `aria-live`
  region (polite, throttled, not every frame).
- Check dark mode contrast of the fill, a visible focus ring, and a touch target
  of at least 44 x 44 px. On touch, suppress the context menu / text selection
  a long press would otherwise trigger.

## 4. Apply and exclude

**Apply** — irreversible or high-impact actions:

- delete / remove / discard (single and bulk)
- revoke an API key
- transfer ownership; immediate permission change (role change)
- withdraw consent
- hard merge that cannot be recovered after merging
- archive that removes the item from the list
- reset that loses in-progress input

**Exclude** — frequent or reversible actions, where a hold only adds confirm
fatigue. Keep the existing confirm dialog:

- discard unsaved changes — the prompt shown when the user closes or navigates
  away from an edit (they already chose to leave). An explicit reset / clear
  button that wipes the input is the apply case "reset" above.
- leave-page confirm
- reversible operational settings: publish, feature-flag lock/unlock,
  threshold change

Unlisted action: apply the decision question in SKILL.md.

## Review checklist

- [ ] Every action in the apply list uses hold-to-confirm; none in the exclude
      list does.
- [ ] Hold time comes from one constant; bulk uses 2 s.
- [ ] Release, pointer leave/cancel (touch too), blur and dialog close all
      cancel and reset.
- [ ] Label states the long-press method.
- [ ] Keyboard hold works; an already-held key or auto-repeat starts nothing.
- [ ] Assistive tech that cannot hold has a two-step path.
- [ ] Reduced motion shows text progress.
- [ ] `aria-live` announces the requirement and progress.
- [ ] Dark mode, focus ring, touch target checked.

## Out of scope

This skill is the rule, not a component. The hold button itself is built in each
project's own issue. CLI and shell-help UX belongs to `ux-guidelines`.
