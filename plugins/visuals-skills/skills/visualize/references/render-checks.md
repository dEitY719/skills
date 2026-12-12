# Render Checks — optional browser pass after verify-html.sh

`verify-html.sh` reads the file as text. Some rules can only be judged in a
real browser: layout at a given width, computed styles, what a script does
when it runs. `render-check.mjs` loads the page in headless Chromium and
checks those rules. It is an **optional** step. Run it only after
`verify-html.sh` exits 0. It never replaces that step.

Selection rule: if a rule can be judged from the text, `verify-html.sh` owns
it. If it needs computed style or script output, `render-check.mjs` owns it.
No rule is in both.

## Run

Use the same `$_skill` guard block as the one at the top of
[checklist.md](checklist.md), then:

```sh
node "$_skill/lib/vendor/render-check.mjs" --profile viz <output>.html
```

| Exit | Meaning | What you do |
|------|---------|-------------|
| 0 | Every check passed | Continue |
| 1 | At least one `[FAIL]` | Fix the HTML, rewrite the file, run it again |
| 2 | Usage or file error, or the local file did not reach `load` within 30s (`cannot load`) | Fix the command line or the file |
| 3 | Skipped. **Nothing was checked**: Node, global `playwright` or its Chromium is missing, Chromium failed to launch (`[MISSING]`), or an external `http(s)` resource the page loads could not be fetched here (`[SKIP] network`) | Tell the user the render check was skipped, and pass on the `[MISSING]` / `[SKIP] network` lines exactly as printed. Do not install anything or change TLS settings yourself. Continue with delivery |

`node: command not found` (shell exit 127) has the same meaning as exit 3:
Node is missing. A skipped render check never blocks delivery.

The one-time setup is a human decision. The checker never installs anything.
It finds Playwright through `npm root -g`, because a plain
`import 'playwright'` cannot see a global install:

```sh
npm install -g playwright
npx playwright install chromium
```

On a corporate network, check `npm config get registry` and the browser
download mirror (`PLAYWRIGHT_DOWNLOAD_HOST`) before you install.

## What it checks (`--profile viz`)

Output lines are `[OK] <id>`, `[FAIL] <id>: <reason>`, or
`[SKIP] <id>: <reason>` when a check does not apply. A summary line comes
last. The first line, `format: <name>`, is a short form of 0.4.0's Layer 1
format detection (slide-deck, poster, dashboard, timeline, infographic,
generic).

| Check | Pass condition | Skipped when |
|-------|----------------|--------------|
| `zero-console-errors` | No console error or uncaught exception on load or during the checks (reported last) | never |
| `no-overflow-375` / `-768` / `-1440` | `scrollWidth` <= viewport width. A failure names the widest unclipped element | a fixed-dimension poster ([type-rules.md](type-rules.md) sizes), below its own width, while its body still keeps that width at the narrower viewport (a responsive body that only measures a poster size at 1440px is checked) |
| `theme-toggle-works` | Clicking a visible `.theme-toggle` (else calling `cycleTheme()`) changes the `html` class; the original class is restored afterwards | no toggle (`verify-html.sh` already fails that) |
| `theme-colors-distinct` | In each theme, body background != text color, and the two themes have different backgrounds | no toggle |
| `chart-container-dimensions` | Every Chart.js canvas's parent is >= 300px tall (hidden slides are not measured) | no Chart.js charts |
| `chart-tooltips-enabled` | No chart sets `plugins.tooltip.enabled: false` | no Chart.js charts |
| `section-spacing` | Consecutive outermost `<section>`s stacked one under the other are >= 48px apart, or both sections around a shorter gap have >= 48px of their own margin + padding. Nested and side-by-side sections are not compared | a slide deck, or no vertically stacked pair |
| `card-padding` | Every `.card` has >= 24px padding on all sides, >= 20px inside a timeline ([sizing-rules.md](sizing-rules.md)) | no `.card` |

The thresholds are the same as in careerhackeralex/visualize 0.4.0, except
the 20px timeline-card minimum from [sizing-rules.md](sizing-rules.md). The
`--profile deck` checks belong to `visuals:slides`. That skill's
`references/checklist.md` lists them.

## Notes

- The page loads its CDN scripts and fonts. The checker waits for `load`
  (30s), then up to 5s more for the network to go idle; a page that never
  idles is not a failure. If any external `http(s)` request fails (offline,
  blocked, certificate error), on load or later during the checks, the run stops with `[SKIP] network` and exit
  3: the environment, not the page, is at fault, so nothing is judged. A
  request that fails only during the checks does not hide a `[FAIL]`, a page
  console error included: that run still exits 1, with a `[NOTE] network` line
  naming the failed request. The failed request's own console line is not
  counted against the page.
- TLS certificates are checked. Behind a TLS-intercepting corporate proxy
  that re-signs HTTPS, every CDN load fails certificate validation and the
  run skips. `RENDER_CHECK_IGNORE_HTTPS_ERRORS=1` turns certificate checks
  off for that run. It is an **insecure mode the user chooses explicitly**;
  never set it on your own:

  ```sh
  RENDER_CHECK_IGNORE_HTTPS_ERRORS=1 node "$_skill/lib/vendor/render-check.mjs" --profile viz <output>.html
  ```
- After a clean run, you can also do the optional visual self-check in
  [vision-eval.md](vision-eval.md) if you have a screenshot.
