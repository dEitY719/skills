# Slide Curation — turning a document into narrative beats

The markup is the easy part. The reason a hand-made deck beats a generated
one is **editorial compression**: someone decided what the document is
*about*, and cut the rest. A heading-to-slide `map()` produces a deck that
reads like a table of contents, which is exactly what a leadership audience
does not want.

So: read the whole document first, decide the beats, *then* write HTML.

## Why 1:1 heading mapping fails

Measured on the reference deck (`avatar-realization-vision-and-roadmap`):

- source: 39 headings (`##` + `###`) over 535 lines
- deck: **15 slides**
- section 3 had 4 `###` subsections (Card / Role / Task / Skill) → collapsed
  into **one** slide, because they are four facets of a single idea
  ("what an avatar is made of")
- section 5 had 5 `###` subsections (5.1–5.5) → **two** slides survived
  (the export feature, the four-values summary); the rest were folded into
  neighbouring slides or cut as operational detail
- the reference list at the end became **zero** slides

The ratio is not the point — the *judgement* is. Headings mark where an
author changed topic in prose. Slides mark where a presenter changes what
the audience should be thinking about. Those are different rhythms.

## Step A — read the whole document

Do not start outlining after the first screenful. You need the ending to
know what the opening should set up. While reading, note:

- the single claim the document is making (this becomes the hero headline)
- the ask / call to action (this becomes the closing slide)
- 3–5 structural phases (`WHY` → `WHAT` → `NOW` → `NEXT` → `START`); these
  become `data-phase` values and give the deck a shape
- in default mode, identify reference material, appendices, link dumps and changelogs for possible cuts; in detail mode retain their information and evidence. A paragraph's trailing citation links are not a dump: they survive as
  that slide's source strip (Step D)

## Step B — pick the beats

Target roughly **one slide per 30–40 source lines**, then adjust by
judgement. Treat it as a starting estimate, never as arithmetic:

| Source length | Typical deck |
|---|---|
| under 150 lines | 5–8 slides |
| 150–400 lines | 8–13 slides |
| 400–800 lines | 12–18 slides |
| over 800 lines | 15–20 slides, and ask the user whether to split |

For default mode these estimates guide curation, not a hard limit. In `--detail` mode preserve all facts, context and evidence, including appendices when informative. Build an inventory against source line ranges and audit every item and its supporting evidence against the finished deck. Use as many slides as needed; do not compress information away to meet a slide count.

**Merge** when: consecutive headings are facets of one concept; a section is
a short list that fits as a card grid inside its parent's slide; a section
is only a bridge sentence.

**Split** when: one heading contains two distinct claims; a heading holds a
long process the audience must follow step by step; a table has more than
about 5 rows and its rows are the actual content.

**Cut in default mode** when: it is a reference list, a link dump, a caveat only the author
cares about, or repeats a point already made. Cutting is the skill. Tell
the user what you cut in the outline so they can veto it. The citation links
that close a kept paragraph are the one exception — they move to the source
strip instead (Step D), so the slide's claim can still be checked.

## Step C — draft the slide outline BEFORE any HTML

This is the main quality lever of the whole skill. Print it to the user as
a table and let them react. It costs one short message and saves a rewrite
of a 3000-line file.

```
Outline (15 slides)

 #  id           label                       archetype        phase   source
 1  hero         아바타 현실화                hero             INTRO   L1-33
 2  gap          업무 맥락의 공백             two-column       WHY     L35-49
 3  definition   아바타의 정의                comparison       WHAT    L51-66
 4  anatomy      Card/Role/Task/Skill 구조    data-callout     WHAT    L68-121
 ...
15  action       지금 시작할 한 가지          closing          START   L465-524

Cut: 참고 자료 (link list), 5.2/5.4 (folded into #6)
```

Each row must carry: slide number, `id` slug (kebab-case, ASCII, short —
it is a unique slide identifier), a human label for `aria-label`, the archetype,
the `data-phase`, and which source lines it draws from. The source-line
column is what keeps you honest — a slide with no source range is a slide
you invented.

**Check the ranges mechanically before printing the outline.** A range you
wrote from memory can point past the end of the file, and nothing downstream
notices. Count the lines with `awk` (`wc -l` misses a last line that has no
newline), then feed every slide's range as the outline prints it (`L1-33`,
or `L12` for a single line; an en dash `L1–33` is read as a hyphen):

```sh
total=$(awk 'END { print NR }' "<input.md>")
printf '%s\n' L1-33 L35-49 L51-66 | awk -v t="$total" '
  { gsub(/L/, ""); gsub(/–/, "-"); n = split($0, r, "-"); s = r[1] + 0; e = (n > 1 ? r[2] : r[1]) + 0 }
  s < 1 || e > t || s > e { printf "[FAIL] outline source range L%s (file has %d lines)\n", $0, t; bad = 1 }
  END { exit bad }'
```

Any `[FAIL]` is fixed in the outline before a line of HTML is written. Ranges
may overlap a little — a hero line often reappears — but two slides that share
more than half of the smaller range are probably one beat drawn twice: merge
them, or say in the outline why they are two.

## Step D — slide archetypes

Pick one per beat. Use fixed-canvas treatments rather than scroll chrome. Copy the source-strip and matrix patterns from `deck-skeleton.md` and adapt their contents.

| Archetype | Use for | Treatment |
|---|---|---|
| hero | opening claim | bold headline and supporting line |
| content | supporting points | cards or short list |
| section-divider | phase change | one prominent statement |
| two-column | contrasts | balanced columns |
| comparison | alternatives | labelled side-by-side panels |
| data-callout | a sourced figure | large figure and context |
| quote/statement | source thesis | prominent quotation |
| process | ordered steps | numbered steps |
| roadmap | phases | horizontal timeline |
| matrix | dot membership table | accessible matrix and equivalent list |
| closing | action | focused call to action |

Rules that keep archetypes from degenerating:

- **One idea per slide.** A second idea means a second slide or a cut.
- **Max ~40 words of body copy per slide**, headline max ~10 words. A
  leadership deck is read at a glance while someone talks over it.
- **Never repeat an archetype three times in a row.** Alternate slide
  variants too (see the rhythm in `deck-skeleton.md`).
- **Prose becomes structure.** A source paragraph becomes a card grid, a
  diagram, or a statement — never a wall of `<p>`.
- **Every number, name, and quote comes from the source.** Compression is
  allowed; invention is not. If a slide needs a figure the document does
  not contain, cut the slide.

### Source strip — keep a paragraph's citations, not the link dump

A source paragraph often ends with the links that back it, joined by `·`
after the closing punctuation:

```
... 지난 분기 대비 처리량이 두 배가 됐다. [주간 리포트](https://…) · [회고 보드](https://…)
```

Only that shape qualifies: one link, or several separated by `·`, after a
sentence that ends in `.` `?` `!` (or a closing `**`). Take them out of the body and put them
in a `<footer class="slide__sources">` as the last child of that slide — same link text, same absolute URLs, joined by ` · `, each
with `target="_blank" rel="noopener noreferrer"`. Style the strip to fit the canvas. The verifier fails a
relative or `#` href in the strip.

A citation whose URL in the source is relative (`[spec](docs/spec.md)`) has no
absolute form you can know: do not guess a host or repo for it. Keep its link
text in the strip as plain text, without an `<a>`, and add
`[WARN] relative citation kept as text: <url>` to the outline, so the source
stays named and the reader is told why it is not clickable.

In default mode, everything else can be cut: a section that is a list of links, a
"References" appendix, a link in the middle of a sentence. Report those cuts
in the outline as before.

### Matrix — a `●` table as dots and an accessible list

When a source table marks membership with `●` and blanks in every cell
outside its row-header column (task x asset, skill x feature), render it as the **matrix** archetype: the same facts twice,
exactly one copy visible.

- Matrix: `<table class="matrix">`, row headers as `<th scope="row">`,
  each `●` as `<span class="use-dot" role="img" aria-label="…">` and each
  blank as `<span class="sr-only">…</span>`, both labels in the deck's
  language (`사용` / `사용 안 함`), so a screen reader hears every cell.
- Alternative list: `<ul class="usage-list">`, one `<li>` per row — the row
  title, then the columns it marks joined by ` · `. Choose one accessible representation for the fixed canvas; do not duplicate visible information.

If any cell holds something other than `●` or blank — a number, `full`, a
note — do not force it into dots: render an ordinary table with the
`content` archetype instead. The deck takes whatever document it is given,
so a mixed table is a fallback, never a refusal.

## Step E — sanity-read the deck as a story

Read the 15 headlines in order, out loud, ignoring everything else. They
should form a coherent argument on their own. If two consecutive headlines
say the same thing, merge. If the sequence lurches, reorder or add a
section-divider. This 60-second pass catches most curation errors.
