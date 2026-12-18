---
name: ux-destructive-actions
description: >-
  Long-press rule for irreversible GUI actions (1.5s single, 2s bulk) and when
  to keep a plain dialog. Use when building or reviewing a 삭제·폐기·되돌릴 수
  없는 UI button, "long press 삭제", "destructive action confirm".
allowed-tools: Read, Glob, Grep
metadata:
  model_recommendation:
    tier: sonnet
    reason: "rule lookup applied to UI code"
    claude: prefer
    non_claude: advisory-only
license: MIT
---

# UX Destructive Actions Skill

## Help

If the argument is `-h`, `--help`, or `help`, read `references/help.md` and output it verbatim, then stop.

## Objective

One shared rule for GUI actions a user cannot undo: a click followed by a
dialog click is easy to pass on habit, so the final confirm becomes a **long
press with visible progress**. The user notices the intent once more and can
let go to cancel. This skill holds the rule; each project implements the
component in its own issue.

A review only reports; edit code only when the user asks to build or fix.

Scope is GUI only. Shell help text and CLI output are `ux-guidelines`
(`/authoring:ux-guidelines`); this skill does not touch them.

## Rules

Read `references/rules.md` for the full rule set, the reasoning, and the
review checklist. Summary:

1. **Hold time** — single delete/discard **1.5 s**, bulk delete **2 s**. One
   constant, overridable per call site through a prop (e.g. `holdMs`).
2. **Behavior** — a fill or ring shows progress while held; only a complete
   hold runs the action. Release, pointer leave or cancel, focus loss or dialog
   close cancels and resets at once.
   The label states the method ("길게 눌러 삭제"). Keep the confirm dialog and
   make **only its confirm button** hold-to-confirm.
3. **Accessibility** — Space/Enter held advances, release cancels, and only a
   fresh press starts; assistive tech that cannot hold gets a separate two-step control;
   `prefers-reduced-motion` swaps animation for a number or text; announce the
   hold requirement and progress via `aria-live`; check dark mode, focus ring
   and touch-target size.
4. **Apply / exclude** — apply to irreversible or high-impact actions; keep the
   plain dialog for frequent or reversible ones (lists below).

## Decision question

Ask both before choosing:

> If this runs by mistake, can the user undo it on their own? How often do they
> do it?

Cannot undo: long press — except the frequent leave/close prompts guarding the
user's own unsaved edits. Can undo: long press only when high impact and
infrequent; otherwise keep the dialog, or a hold adds confirm fatigue.

| Apply long press | Keep the plain dialog |
|---|---|
| delete / remove / discard (single and bulk) | discard unsaved changes (close/leave prompt) |
| revoke an API key | leave-page confirm |
| transfer ownership | publish, feature-flag lock/unlock, threshold change |
| immediate permission or role change | (any reversible operational setting) |
| withdraw consent | |
| hard merge with no recovery | |
| archive that removes the item from the list | |
| explicit reset/clear button that loses input | |

## Linking from a project

A project's design doc points here in one line instead of restating the rule:

```markdown
Destructive actions follow [ux-destructive-actions](https://github.com/dEitY719/authoring-skills/blob/main/skills/ux-destructive-actions/SKILL.md) (long press, 1.5 s single / 2 s bulk).
```

## Output

When reviewing or building a UI, list each destructive action with its verdict:

```
[OK] authoring:ux-destructive-actions — actions=<n> long_press=<n> dialog_kept=<n>
  <file:line>  <action>  long-press <1.5s|2s> | keep-dialog (<reason>)
```

Name any action the decision question could not settle as an open question for
the user; do not guess.
