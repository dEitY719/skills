#!/usr/bin/env bash
# Shared post-write verifier for the visualize and slides skills.
# Encodes the machine-checkable items of their pre-flight checklists; the
# judgement calls (curation, typography, delivery hygiene) stay with the human.
#
#   bash lib/verify-html.sh --profile viz  <file.html>
#   bash lib/verify-html.sh --profile deck <file.html>
#
# Exit 0 = every item OK, 1 = at least one item failed, 2 = usage/file error.
set -euo pipefail

usage() {
  printf 'usage: verify-html.sh --profile viz|deck <file.html>\n' >&2
  printf '       verify-html.sh --selftest\n' >&2
  exit 2
}

# --selftest: regression cases for the checks that have actually been wrong.
# No framework on purpose - this repo ships no test runner. Cases 2 and 3 are
# the PR #24 review finding: a bare "prefers-color-scheme" substring search
# failed every skeleton-derived file, because the required JS first-visit
# detection spells it window.matchMedia('(prefers-color-scheme: light)').
selftest() {
  local self tmp out fails=0
  self="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
  tmp="$(mktemp -d)"
  # shellcheck disable=SC2064  # expand tmp now, not at trap time
  trap "rm -rf '$tmp'" EXIT

  expect_in() { # <label> <checker output> <expected substring>
    # A here-string, not a pipe: grep -q exits at the first match and a
    # printf still writing gets SIGPIPE.
    if grep -qF -- "$3" <<<"$2"; then
      printf '[OK] selftest: %s\n' "$1"
    else
      printf '[FAIL] selftest: %s -- expected output line: %s\n' "$1" "$3"
      fails=$((fails + 1))
    fi
  }
  expect_line() { # <label> <profile> <file> <expected substring>
    # Capture first: under `set -o pipefail` a failing checker run would make
    # the pipeline non-zero even when grep matched.
    local out
    out=$(bash "$self" --profile "$2" "$3" 2>&1 || true)
    expect_in "$1" "$out" "$4"
  }
  expect_status() { # <label> <expected rc> <args...>
    local label="$1" want="$2" got=0
    shift 2
    bash "$self" "$@" >/dev/null 2>&1 || got=$?
    if [ "$got" -eq "$want" ]; then
      printf '[OK] selftest: %s\n' "$label"
    else
      printf '[FAIL] selftest: %s -- exit %d, expected %d\n' "$label" "$got" "$want"
      fails=$((fails + 1))
    fi
  }

  # 2. REGRESSION: the required JS OS-preference detection must NOT trip the
  #    class-based-theming check.
  cat >"$tmp/js-theme.html" <<'HTML'
<html class="theme-dark"><body><main id="main-content">x</main>
<style>.theme-light{color:#000}</style>
<script>var t = window.matchMedia('(prefers-color-scheme: light)').matches;</script>
</body></html>
HTML
  expect_line "JS matchMedia allowed" viz "$tmp/js-theme.html" \
    "[OK] no @media prefers-color-scheme"

  # 3. a real CSS media query still fails
  cat >"$tmp/css-theme.html" <<'HTML'
<html class="theme-dark"><body><main id="main-content">x</main>
<style>.theme-light{color:#000}
@media (prefers-color-scheme: dark){:root{--bg:#000}}</style>
</body></html>
HTML
  expect_line "CSS @media prefers-color-scheme rejected" viz "$tmp/css-theme.html" \
    "[FAIL] no @media prefers-color-scheme"

  # 4. the id alone must not satisfy the <main> landmark
  cat >"$tmp/no-main.html" <<'HTML'
<html class="theme-dark"><body><a href="#main-content">skip</a>
<div id="main-content">x</div><style>.theme-light{color:#000}</style></body></html>
HTML
  expect_line "skip-link target is not a landmark" viz "$tmp/no-main.html" \
    '[FAIL] <main id="main-content">'

  # 6. usage errors
  expect_status "bad profile exits 2" 2 --profile bogus "$tmp/js-theme.html"
  expect_status "missing file exits 2" 2 --profile viz "$tmp/nope.html"

  # 7. REGRESSION: `display: revert` in @media print does not hide the menu.
  #    Both fixtures carry a screen-side `.viz-menu-dropdown { display: none }`
  #    so a prefix match on the class name cannot satisfy the check either.
  cat >"$tmp/print-revert.html" <<'HTML'
<html class="theme-dark"><body><main id="main-content">x</main>
<style>.theme-light{color:#000} .viz-menu-dropdown { display: none; }
@media print { .viz-menu, .reveal { display: revert; } }</style>
</body></html>
HTML
  expect_line "print display:revert rejected" viz "$tmp/print-revert.html" \
    "[FAIL] print hides .viz-menu"
  cat >"$tmp/print-none.html" <<'HTML'
<html class="theme-dark"><body><main id="main-content">x</main>
<style>.theme-light{color:#000} .viz-menu-dropdown { display: none; }
@media print { .viz-menu, .skip-to-content { display: none !important; } }</style>
</body></html>
HTML
  expect_line "print display:none accepted" viz "$tmp/print-none.html" \
    "[OK] print hides .viz-menu"

  # 8. REGRESSION: the skeleton shipped a second, outer <main id="main-content">.
  #    The landmark check above is satisfied by either one, so only a count
  #    catches it.
  cat >"$tmp/two-mains.html" <<'HTML'
<html class="theme-dark"><body><main id="main-content">
<main id="main-content" role="main">x</main></main>
<style>.theme-light{color:#000}</style></body></html>
HTML
  expect_line "duplicate <main> caught" viz "$tmp/two-mains.html" \
    "[FAIL] exactly one <main>"

  # 9. REGRESSION: #18's one-line grep missed a .card:hover written across
  #    several lines, so excalidraw-diagram.html and visualize-usage.html
  #    falsely passed. The rule below is deliberately multi-line.
  cat >"$tmp/card-transform.html" <<'HTML'
<html class="theme-dark"><body><main id="main-content">x</main>
<style>.theme-light{color:#000}
.card:hover {
  box-shadow: 0 8px 16px rgba(0,0,0,0.08);
  transform: translateY(-2px);
}</style></body></html>
HTML
  expect_line "multi-line .card:hover transform caught" viz "$tmp/card-transform.html" \
    "[FAIL] .card:hover has no transform"

  # 10. and an unrelated class that merely ENDS in -card must not be read as
  #     .card - docs/skill-output/excalidraw-diagram-usage.html ships exactly
  #     this and is correct.
  cat >"$tmp/sibling-card.html" <<'HTML'
<html class="theme-dark"><body><main id="main-content">x</main>
<style>.theme-light{color:#000}
.swatch-card:hover { transform: translateY(-3px); }
.card:hover { box-shadow: 0 8px 16px rgba(0,0,0,0.08); }</style></body></html>
HTML
  expect_line "sibling -card:hover transform allowed" viz "$tmp/sibling-card.html" \
    "[OK] .card:hover has no transform"

  # 11. #48: a .slide__sources citation must be an absolute URL. The strip
  #     wraps its attributes and carries a second class, as formatted files do.
  cat >"$tmp/sources-ok.html" <<'HTML'
<section class="slide" id="a"><footer
  class="slide__sources reveal"><a href="https://example.com/a" target="_blank"
  rel="noopener noreferrer">A</a> · <a href='HTTP://example.com/b' target=_blank
  rel='noopener'>B</a></footer>
<a href="docs/not-a-source.md">body link, not checked</a></section>
HTML
  expect_line "absolute slide__sources links accepted" deck "$tmp/sources-ok.html" \
    "[OK] slide__sources links absolute (2)"
  expect_line "slide__sources rel/target accepted" deck "$tmp/sources-ok.html" \
    "[OK] slide__sources links open in a new tab with rel=noopener (2)"
  sed 's|https://example.com/a|docs/a.md|' "$tmp/sources-ok.html" >"$tmp/sources-rel.html"
  expect_line "relative slide__sources link caught" deck "$tmp/sources-rel.html" \
    "[FAIL] slide__sources links absolute"
  sed 's|rel="noopener noreferrer"|rel="noreferrer"|' "$tmp/sources-ok.html" >"$tmp/sources-rel2.html"
  expect_line "slide__sources link without noopener caught" deck "$tmp/sources-rel2.html" \
    "[FAIL] slide__sources links open in a new tab"
  # 12. PR #49 review: a single-quoted class, and a nested element of the
  #     strip's own tag, must neither hide the strip nor end it early.
  cat >"$tmp/sources-nested.html" <<'HTML'
<section class="slide" id="a"><p class='slide__sources'><a href="https://e.com/a"
  target="_blank" rel="noopener">A</a><p>inner</p><a href="b.md">B</a></p></section>
HTML
  expect_line "single-quoted, nested strip still scanned" deck "$tmp/sources-nested.html" \
    "[FAIL] slide__sources links absolute"
  # 13. PR #49 review (agy): the bare class="slide__sources", with no second
  #     class, is found - the closing quote ends the class token.
  printf '%s\n' '<section class="slide" id="a"><footer class="slide__sources"><a href="x.md">X</a></footer></section>' \
    >"$tmp/sources-bare.html"
  expect_line "bare class=slide__sources found" deck "$tmp/sources-bare.html" \
    "[FAIL] slide__sources links absolute"

  # 15. #53: the checkers must not pipe a producer into grep -q. grep -q exits
  #     at its first match; under pipefail the producer, still writing, takes
  #     SIGPIPE and the if reads a match as a miss. Each match sits at the
  #     front of ~180 KB of padding, well past one 64 KB pipe buffer, so a
  #     piped checker loses that race on every run instead of now and then.
  { printf '%s\n' '<html class="theme-dark"><body><main id="main-content">x</main>' \
      '<style>.theme-light{color:#000}' '.card:hover { transform: translateY(-2px); }' \
      '@media print { .viz-menu { display: none; }'
    awk 'BEGIN { for (i = 0; i < 8000; i++) print ".pad { color: #000; }" }'
    printf '%s\n' '}</style>'
    awk 'BEGIN { for (i = 0; i < 8000; i++) print "<p>padding</p>" }'
    printf '%s\n' '</body></html>'
  } >"$tmp/large.html"
  # One checker run, three assertions: the file is large, so do not pay for it thrice.
  out=$(bash "$self" --profile viz "$tmp/large.html" 2>&1 || true)
  expect_in "large input: .card:hover transform still caught" "$out" \
    "[FAIL] .card:hover has no transform"
  expect_in "large input: <main> landmark still found" "$out" \
    '[OK] <main id="main-content">'
  expect_in "large input: print .viz-menu rule still found" "$out" \
    "[OK] print hides .viz-menu"

  if [ "$fails" -eq 0 ]; then
    printf '[OK] verify-html selftest: all cases passed\n'
    exit 0
  fi
  printf '[FAIL] verify-html selftest: %d case(s) failed\n' "$fails"
  exit 1
}

PROFILE=""
FILE=""
while [ $# -gt 0 ]; do
  case "$1" in
    --profile) [ $# -ge 2 ] || usage; PROFILE="$2"; shift 2 ;;
    --selftest) selftest ;;  # never returns
    -*) usage ;;
    *) [ -z "$FILE" ] || usage; FILE="$1"; shift ;;
  esac
done

case "$PROFILE" in viz|deck) ;; *) usage ;; esac
[ -n "$FILE" ] || usage
if [ ! -f "$FILE" ] || [ ! -r "$FILE" ]; then
  printf 'verify-html.sh: cannot read file: %s\n' "$FILE" >&2
  exit 2
fi

PASSED=0
FAILED=0
ok()  { printf '[OK] %s\n' "$1"; PASSED=$((PASSED + 1)); }
bad() { printf '[FAIL] %s: %s\n' "$1" "$2"; FAILED=$((FAILED + 1)); }

# grep -c exits 1 when the count is 0, which set -e would treat as fatal.
count_lines() { grep -cF -- "$1" "$FILE" || true; }
count_lines_re() { grep -cE -- "$1" "$FILE" || true; }
# -o counts occurrences rather than lines; grep -c cannot do that.
count_hits() {
  local n
  n=$(grep -oF -- "$1" "$FILE" | wc -l | tr -d '[:space:]' || true)
  printf '%s\n' "${n:-0}"
}
# One tag per line: a formatted file wraps a tag's attributes across several
# lines, so ids and hrefs must be read from the tag, not from a line.
# A backslash-newline, not \n: BSD/macOS sed writes \n in a replacement as "n".
flatten_tags() { tr '\n' ' ' <"$FILE" | sed 's/</\
</g'; }
# One CSS rule per line: `selectors {  declarations`. A rule is routinely
# written across several lines, and a per-line grep then reads the selector
# and the declarations as unrelated text - that is how #18's reproducer let
# two multi-line `.card:hover` rules through. Splitting on `}` instead of on
# the newline keeps each selector glued to the block it opens.
flatten_rules() { tr '\n' ' ' <"$FILE" | tr '}' '\n'; }
# The first `@media print` at-rule's body, brace-counted so that a nested
# rule's own `}` cannot end it early. A whole-file grep cannot answer "does
# PRINT hide this", only "is it hidden somewhere".
print_block() {
  tr '\n' ' ' <"$FILE" | awk '
    { i = index($0, "@media print"); if (!i) exit
      s = substr($0, i); d = 0
      for (j = 1; j <= length(s); j++) {
        c = substr(s, j, 1)
        if (c == "{") d++
        else if (c == "}" && --d == 0) break
        printf "%s", c
      }
      print "" }'
}
# present <label> <fixed-string>
present() { if grep -qF -- "$2" "$FILE"; then ok "$1"; else bad "$1" "'$2' not found"; fi; }
# count_eq <label> <fixed-string> <expected-lines> <why-that-many>
count_eq() {
  local got
  got=$(count_lines "$2")
  if [ "$got" -eq "$3" ]; then ok "$1 ($got)"; else bad "$1" "$got, expected $3 ($4)"; fi
}

check_viz() {
  local miss n p hits canvases imgroles flat tags

  miss=""
  for p in theme-dark theme-light; do
    grep -qF -- "$p" "$FILE" || miss="$miss $p"
  done
  if [ -z "$miss" ]; then
    ok "theme classes"
  else
    bad "theme classes" "missing:$miss"
  fi

  # Theming is class-based only; a CSS media query defeats the manual toggle.
  # Scoped to the at-rule: the JS first-visit detection
  # window.matchMedia('(prefers-color-scheme: light)') is REQUIRED by
  # checklist.md and must not trip this. See selftest cases 2 and 3.
  # Requiring the opening brace keeps prose and comments that merely NAME the
  # at-rule from failing - skeleton.md's own "class-based ONLY - no @media
  # prefers-color-scheme" comment is the case that forced this.
  n=$(count_lines_re '@media[^{]*prefers-color-scheme[^{]*\{')
  if [ "$n" -eq 0 ]; then
    ok "no @media prefers-color-scheme"
  else
    bad "no @media prefers-color-scheme" \
      "$n CSS media quer(y|ies) theme by OS; theming must be class-based"
  fi

  present "viz-menu" '.viz-menu'
  present "cycleTheme()" 'cycleTheme('
  present "toggleMenu()" 'toggleMenu('
  present "downloadImage()" 'downloadImage('
  present "@media print" '@media print'
  # `display: revert` restores the UA default, it does not hide - the skeleton
  # shipped exactly that and printed the hamburger onto the page.
  # Capture, then grep a here-string - never `producer | grep -q`: grep -q
  # exits at the first match, the producer still writing takes SIGPIPE, and
  # pipefail turns a match into a miss (#53, selftest case 15). No `|| true`
  # on these captures: a failing producer must abort under set -e (fail
  # closed), never read as "no match" - for .card:hover that would be an [OK].
  flat=$(print_block | tr '}' '\n')
  if grep -qE '(^|[^-[:alnum:]_])\.viz-menu([^-[:alnum:]_{][^{]*)?\{[^{]*display:[[:space:]]*none' <<<"$flat"; then
    ok "print hides .viz-menu"
  else
    bad "print hides .viz-menu" \
      "@media print sets no display: none on .viz-menu; 'display: revert' does not hide it"
  fi
  present "@media (prefers-reduced-motion)" '@media (prefers-reduced-motion'
  # Requiring the <main> tag itself, not just the id, keeps the skip-link
  # target href="#main-content" from satisfying the landmark.
  tags=$(flatten_tags)
  if grep -qE '^<main[[:space:]][^>]*id="main-content"' <<<"$tags"; then
    ok '<main id="main-content">'
  else
    bad '<main id="main-content">' 'no <main> element carrying id="main-content"'
  fi
  # Two <main> elements is invalid HTML on its own; two carrying the same id is
  # a broken skip link as well. The check above is satisfied by either of them,
  # so the count has to be asserted separately.
  n=$(grep -cE '^<main[[:space:]>]' <<<"$tags" || true)
  if [ "$n" -eq 1 ]; then
    ok "exactly one <main> (1)"
  else
    bad "exactly one <main>" "$n <main> element(s); a document has exactly one"
  fi

  # checklist.md bans a transform on .card:hover (layout shift on hover); a
  # shadow, and a border-color accent, are both fine. `.swatch-card:hover` and
  # friends are unrelated classes - requiring the literal dot excludes them.
  flat=$(flatten_rules)
  if grep -qE '\.card:hover[^{]*\{[^{]*transform[[:space:]]*:' <<<"$flat"; then
    bad ".card:hover has no transform" \
      "transform in the .card:hover rule; hover is shadow (and border-color), not motion"
  else
    ok ".card:hover has no transform"
  fi

  # Match declarations ("--text:") so --text-secondary: cannot satisfy --text.
  miss=""
  for p in --bg --surface --surface-hover --border --text --text-secondary \
           --accent --accent-secondary --positive --negative --warning; do
    grep -qF -- "$p:" "$FILE" || miss="$miss $p"
  done
  if [ -z "$miss" ]; then
    ok "css custom properties"
  else
    bad "css custom properties" "missing:$miss"
  fi

  # `new Chart(` is what creates a chart. A bare 'Chart' also matches prose and
  # the skeleton's commented-out Chart.js pattern, which then demand a
  # Chart.defaults line from a file that draws nothing.
  if ! grep -qE 'new[[:space:]]+Chart[[:space:]]*\(' "$FILE"; then
    ok "charts: none present (skipped)"
  else
    if grep -qE 'Chart\.defaults\.animation[[:space:]]*=[[:space:]]*false' "$FILE"; then
      ok "charts: animation disabled"
    else
      bad "charts: animation disabled" "'Chart.defaults.animation = false' not found"
    fi
    # ponytail: count heuristic, not an HTML parse - every <canvas> is supposed
    # to sit inside a role="img" wrapper, so fewer role="img" than <canvas>
    # proves at least one chart is unlabelled. Upgrade path is a real parse if
    # a file ever carries role="img" on unrelated elements.
    canvases=$(count_hits '<canvas')
    imgroles=$(count_hits 'role="img"')
    if [ "$imgroles" -ge "$canvases" ]; then
      ok "charts: role=img wrappers"
    else
      bad "charts: role=img wrappers" \
        "$imgroles role=\"img\" vs $canvases <canvas (count heuristic)"
    fi
  fi

  # ponytail: indentation heuristic - a declaration indented 0-4 spaces is
  # treated as top-level. Upgrade path is a real JS parse if it false-positives.
  n=$(count_lines_re '^[[:space:]]{0,4}(let|const)[[:space:]]')
  if [ "$n" -eq 0 ]; then
    ok "no top-level let/const"
  else
    hits=$(grep -nE '^[[:space:]]{0,4}(let|const)[[:space:]]' "$FILE" |
      head -5 | cut -d: -f1 | tr '\n' ' ' || true)
    bad "no top-level let/const" "$n occurrence(s); lines: ${hits% }"
  fi
}

check_deck() {
  local n slides flat miss want got slide_ids srcs hits

  flat=$(flatten_tags)
  slides=$(grep -iE "^<section[[:space:]][^>]*class=[\"']([^\"']*[[:space:]])?slide([[:space:]\"'])" <<<"$flat" || true)
  n=$(grep -c . <<<"$slides" || true)
  if [ "$n" -gt 0 ]; then ok "slide count ($n)"; else bad "slide count" "no section.slide found"; fi
  slide_ids=$(sed -nE "s/.*[[:space:]]id=[\"']([^\"']+)[\"'].*/\1/p" <<<"$slides")
  got=$(grep -c . <<<"$slide_ids" || true)
  if [ "$got" -eq "$n" ] && [ "$(printf '%s\n' "$slide_ids" | sort -u | wc -l | tr -d ' ')" -eq "$n" ]; then
    ok "slide IDs unique"
  else bad "slide IDs unique" "every slide needs a distinct id"; fi
  if grep -qE 'width[[:space:]]*:[[:space:]]*1280px' "$FILE" && grep -qE 'height[[:space:]]*:[[:space:]]*720px' "$FILE"; then ok "1280x720 canvas"; else bad "1280x720 canvas" "missing fixed dimensions"; fi
  if grep -iE "^<(script|link|img|iframe|audio|video|source)[[:space:]][^>]*(src|href)=[\"']?" <<<"$flat" | grep -viE "(src|href)=[\"']?data:" >/dev/null || grep -qiE "@import|url\\([[:space:]]*[\"']?([^#d]|d[^a]|da[^t]|dat[^a]|data[^:])" "$FILE"; then
    bad "self-contained resources" "external resource found"
  else ok "self-contained resources"; fi
  if grep -qE 'overflow(-x)?[[:space:]]*:[[:space:]]*(hidden|clip)' "$FILE"; then ok "horizontal overflow guarded"; else bad "horizontal overflow guarded" "no overflow guard"; fi
  if grep -qE '@media[[:space:]]+print' "$FILE" && grep -qE 'page-break-after|break-after[[:space:]]*:[[:space:]]*page' "$FILE"; then ok "print page breaks"; else bad "print page breaks" "print/page break missing"; fi

  # A .slide__sources strip carries a paragraph's citation links (#48). The
  # deck is opened from wherever it was written, so a relative or #anchor href
  # there is a dead citation; only absolute http(s) URLs survive the move.
  # Read from $flat (one tag per line) so a strip whose attributes wrap is found.
  # Either quote style; the strip ends at ITS closing tag, so a nested element
  # of the same tag name is depth-counted rather than ending the scan early.
  # shortcut: tag-level text scan, not an HTML parse - an attribute value that
  # contains '<' or '>' breaks it. Upgrade to a real parser if that ever ships.
  srcs=$(awk '
    !inside && /class=["\047]([^"\047]*[[:space:]])?slide__sources[[:space:]"\047]/ {
      inside = 1; d = 1; t = $0; sub(/^</, "", t); sub(/[[:space:]>].*/, "", t); next }
    inside && $0 ~ ("^<" t "[[:space:]>]") { d++ }
    inside && $0 ~ ("^</" t "[[:space:]>]") && --d == 0 { inside = 0; next }
    inside && /^<[aA][[:space:]>]/ { print }' <<<"$flat")
  n=$(grep -c . <<<"$srcs" || true)
  hits=$(grep -viE "[[:space:]]href=[\"']?https?://" <<<"$srcs" |
    sed -n 's/^\(<[aA][^>]*\)>.*/\1>/p' | head -3 | tr '\n' ' ' || true)
  if [ -z "$hits" ]; then
    ok "slide__sources links absolute ($n)"
  else
    bad "slide__sources links absolute" "non-absolute link(s) in .slide__sources: ${hits% }"
  fi
  # A citation opens outside the deck, so it must not hand the deck's window to
  # the cited page (reverse tabnabbing): target=_blank plus rel=noopener.
  hits=$(grep -viE "[[:space:]]rel=[\"'][^\"']*noopener" <<<"$srcs" |
    sed -n 's/^\(<[aA][^>]*\)>.*/\1>/p' | head -3 | tr '\n' ' ' || true)
  hits="$hits$(grep -viE "[[:space:]]target=[\"']?_blank" <<<"$srcs" |
    sed -n 's/^\(<[aA][^>]*\)>.*/\1>/p' | head -3 | tr '\n' ' ' || true)"
  if [ -z "$hits" ]; then
    ok "slide__sources links open in a new tab with rel=noopener ($n)"
  else
    bad "slide__sources links open in a new tab with rel=noopener" "missing target=_blank or rel=noopener: ${hits% }"
  fi
}

case "$PROFILE" in
  viz) check_viz ;;
  deck) check_deck ;;
esac

TOTAL=$((PASSED + FAILED))
if [ "$FAILED" -eq 0 ]; then
  printf '[OK] verify-html %s: %d/%d passed\n' "$PROFILE" "$PASSED" "$TOTAL"
  exit 0
fi
printf '[FAIL] verify-html %s: %d of %d failed\n' "$PROFILE" "$FAILED" "$TOTAL"
exit 1
