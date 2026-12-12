# Vision Self-Check — optional Layer 3 scoring

This is an optional self-check. Do it only when a screenshot of the output
exists (from a browser tool or a user upload). No script runs it, and CI
never runs it. You, the agent, look at the screenshots and score them. The
rubric comes from careerhackeralex/visualize 0.4.0
(`eval/pipeline/vision-eval.js`, `calibration/anchors.md`).

If you can, use three screenshots: dark theme at 1440px, light theme at
1440px, and dark theme at 375px. For a slide deck, add slides 1, 3 and the
last slide.

## Calibration anchors (fixed, never drift)

| Score | Anchor |
|-------|--------|
| 10 | Apple keynote / Stripe dashboard level |
| 9 | Linear, Vercel, Raycast level: clean type hierarchy, generous whitespace, deliberate palette, dense but uncluttered, every pixel intentional |
| 8 | Polished SaaS product |
| 7 | Good Bootstrap template: correct structure, but spacing, color harmony or hierarchy lacks polish |
| 6 | Amateur but functional |
| 5 | Multiple visible problems |
| 4 | Poor: broken layout or clashing colors |
| 3 | Bad, barely functional |

Be critical but fair. Most outputs score 6-8. A 9 or higher must truly rival
professional design tools. A 5 or lower means obvious, significant problems.

## Dimensions and weights

| ID | Dimension | Weight | Question |
|----|-----------|--------|----------|
| D1 | First Impression | 15% | Would you screenshot this? Does it feel premium? |
| D2 | Typography | 15% | Clear hierarchy, professional sizing and spacing, the intended font in use? |
| D3 | Color | 10% | Harmonious palette, both themes look intentional, good contrast? |
| D4 | Layout | 15% | Good rhythm, generous whitespace, a working mobile view? |
| D5 | Content | 15% | Clear message, real data, no filler or placeholder text? |
| D6 | Information Architecture | 20% | Structured for the audience? Is the key message clear in 5 seconds? Logical flow? |
| D7 | Format Execution | 10% | Does the chosen format serve the content, and are its conventions followed? |

Overall = the weighted sum, 1-10. Give each dimension a score and one
sentence of justification.

## Report

Use the repo notation, not glyphs. Write one line per dimension, then the
overall score and the top three issues:

```
[OK] D1 first-impression 8: <one sentence>
[FAIL] D4 layout 5: <one sentence>
overall 7.4 — top issues: <1>; <2>; <3>
```

`[OK]` means a score of 7 or higher. `[FAIL]` means 6 or lower. Fix each
`[FAIL]` dimension before you deliver, or report it as a known issue. For a
set of outputs, 0.4.0's gates are: ship at average >= 9.0 with none below 8,
acceptable at >= 8.0 with none below 7.
