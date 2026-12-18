ux-destructive-actions — long-press rule for irreversible GUI actions

Usage:
  /authoring:ux-destructive-actions [target]

  target   optional file, component or screen to review or build against the rule

Rules:
  hold 1.5 s for a single delete/discard, 2 s for bulk; visible progress;
  release, pointer leave/cancel, blur or dialog close cancels; keep the dialog,
  hold only its confirm button; fresh Space/Enter hold, two-step path for
  assistive tech, reduced-motion text, aria-live announcements.

Decision question:
  Can the user undo it on their own? How often do they do it?
  Cannot undo -> long press. Can undo -> keep the plain dialog, unless high
  impact and infrequent.

See also:
  /authoring:ux-guidelines   CLI and shell help-text UX (not GUI)
