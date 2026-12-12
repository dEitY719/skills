#!/usr/bin/env node
// Optional render checks for the visualize and slides skills: the
// rules lib/verify-html.sh cannot see because they need a real browser -
// computed styles, layout at three widths, JS results, console errors.
// Ported from careerhackeralex/visualize 0.4.0 eval/pipeline (Layers 1-2,
// render-requiring checks only; thresholds unchanged). Runs AFTER
// verify-html.sh, never instead of it.
//
//   node render-check.mjs --profile viz|deck <file.html>
//
// Exit 0 = every check OK, 1 = a check failed, 2 = usage/file error,
// 3 = skipped, nothing was checked: Node, global playwright or its Chromium
// missing, Chromium failed to launch, or an external (http/https) resource
// the page needs could not be fetched from this environment.
// It never installs anything: the one-time global install is a human call.
import { execFileSync } from 'node:child_process';
import { statSync } from 'node:fs';
import { createRequire } from 'node:module';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

var USAGE = 'usage: render-check.mjs --profile viz|deck <file.html>';

function usage(msg) {
  if (msg) console.error('render-check: ' + msg);
  console.error(USAGE);
  process.exit(2);
}

function missing(what, hint) {
  console.log('[MISSING] ' + what);
  if (hint) console.log(hint);
  console.log('Render check skipped (exit 3). Install once, then re-run:');
  console.log('  npm install -g playwright');
  console.log('  npx playwright install chromium');
  console.log('Behind a corporate proxy: check `npm config get registry` and the browser download mirror (PLAYWRIGHT_DOWNLOAD_HOST) first.');
  process.exit(3);
}

var args = process.argv.slice(2);
var profile = '';
var target = '';
for (var i = 0; i < args.length; i++) {
  if (args[i] === '-h' || args[i] === '--help') { console.log(USAGE); process.exit(0); }
  else if (args[i] === '--profile') profile = args[++i] || '';
  else if (args[i].startsWith('-') || target) usage('unexpected argument: ' + args[i]);
  else target = args[i];
}
if (profile !== 'viz' && profile !== 'deck') usage('--profile must be viz or deck');
if (!target) usage('no file given');
try { if (!statSync(target).isFile()) throw new Error(); } catch (e) { usage('cannot read file: ' + target); }

if (Number(process.versions.node.split('.')[0]) < 18) {
  missing('Node >= 18 (found ' + process.version + '); install a current Node from https://nodejs.org');
}

// `import 'playwright'` resolves from this file's directory, never from the
// global prefix, so find the global node_modules and require from there. An
// npm_config_prefix in the environment is what npm itself obeys first; it is
// read directly because npm 11 prints UUID-like path segments as "***".
var chromium;
try {
  var prefix = process.env.npm_config_prefix || process.env.NPM_CONFIG_PREFIX;
  var root = prefix ? join(prefix, process.platform === 'win32' ? '' : 'lib', 'node_modules')
    : execFileSync('npm', ['root', '-g'], { encoding: 'utf8', shell: process.platform === 'win32' }).trim();
  chromium = createRequire(import.meta.url)(join(root, 'playwright')).chromium;
} catch (e) {
  missing('global playwright package (not under `npm root -g`)');
}
var browser;
try {
  browser = await chromium.launch();
} catch (e) {
  // Name the real error: a sandbox or shared-library failure is not fixed by reinstalling.
  missing('Chromium could not be launched: ' + String(e.message).split('\n')[0],
    'If Chromium is installed, that error is the cause (sandbox, missing shared libraries: try `npx playwright install-deps chromium`).');
}

var failed = 0;
var passed = 0;
// A check that throws (a page script failing mid-toggle, say) is a FAIL.
async function check(id, fn) {
  try {
    var r = await fn();
    report(id, r[0], r[1]);
  } catch (e) {
    report(id, false, 'threw: ' + String(e.message).split('\n')[0]);
  }
}
function report(id, ok, reason) {
  if (ok === null) { console.log('[SKIP] ' + id + ': ' + reason); return; }
  if (ok) { passed++; console.log('[OK] ' + id); return; }
  failed++;
  console.log('[FAIL] ' + id + ': ' + reason);
}

// Certificate checks stay on unless the user opts out: behind a TLS-intercepting
// proxy that re-signs CDN responses, RENDER_CHECK_IGNORE_HTTPS_ERRORS=1 is their
// explicit, insecure choice. Otherwise those loads fail and the run is skipped.
var page = await browser.newPage({ viewport: { width: 1440, height: 900 },
  ignoreHTTPSErrors: process.env.RENDER_CHECK_IGNORE_HTTPS_ERRORS === '1' });
var errors = [];
// The source URL lets a failed external fetch's own console line be told apart.
page.on('console', function (m) { if (m.type() === 'error') errors.push({ text: m.text(), url: m.location().url }); });
page.on('pageerror', function (e) { errors.push({ text: e.message }); });
// External loads that failed or are still pending: this environment, not the
// page, decides those, so they make the run a skip rather than a FAIL.
var netFailed = [];
var netFailedUrls = new Set();
var netPending = new Set();
var external = function (req) { return /^https?:/i.test(req.url()); };
page.on('request', function (req) { if (external(req)) netPending.add(req); });
page.on('requestfinished', function (req) { netPending.delete(req); });
page.on('requestfailed', function (req) {
  if (!external(req)) return;
  netPending.delete(req);
  var why = (req.failure() || {}).errorText || 'failed';
  if (why === 'net::ERR_ABORTED') return;
  netFailed.push(req.url() + ' (' + why + ')');
  netFailedUrls.add(req.url());
});
async function skipIfOffline(includePending) {
  var bad = netFailed.concat(includePending ? [...netPending].map(function (r) { return r.url() + ' (no response)'; }) : []);
  if (!bad.length) return;
  await browser.close();
  console.log('[SKIP] network: ' + bad.length + ' external request(s) failed, first: ' + bad[0]);
  console.log('Render check skipped (exit 3): this environment cannot fetch what the page loads, so nothing was checked.');
  console.log('Behind a TLS-intercepting proxy, RENDER_CHECK_IGNORE_HTTPS_ERRORS=1 turns certificate checks off for this run (insecure; your call).');
  process.exit(3);
}
try {
  await page.goto(pathToFileURL(resolve(target)).href, { waitUntil: 'load', timeout: 30000 });
} catch (e) {
  await skipIfOffline(true);
  await browser.close();
  console.error('render-check: cannot load ' + target + ': ' + e.message.split('\n')[0]);
  process.exit(2);
}
// Late fetches (charts, fonts) get a short settle; a page that never idles is not a failure.
await page.waitForLoadState('networkidle', { timeout: 5000 }).catch(function () {});
await page.waitForTimeout(1000);
await skipIfOffline(false);

// Layer 1, trimmed to what the report needs: the dominant format by DOM signal.
var detected = await page.evaluate(function () {
  var q = function (s) { return document.querySelectorAll(s).length; };
  var b = document.body.getBoundingClientRect();
  if (q('.slide, [data-slide]') >= 2) return ['slide-deck', b.width];
  // The fixed-dimension sizes of type-rules.md § Single-Screen / Fixed-Dimension.
  var fixed = [[1080, 1080], [1080, 1350], [1080, 1920], [1920, 1080]].some(function (d) {
    return Math.abs(b.width - d[0]) < 80 && Math.abs(b.height - d[1]) < 80;
  });
  if (fixed) return ['poster', b.width];
  if (q('canvas') >= 1 && q('.card, [class*="card"]') >= 3) return ['dashboard', b.width];
  if (q('[class*="timeline"]')) return ['timeline', b.width];
  if (q('section') >= 3) return ['infographic', b.width];
  return ['generic', b.width];
});
var format = detected[0];
var posterWidth = Math.round(detected[1]);
console.log('format: ' + format);

// Ends at 1440x900, the last pass.
for (var width of [375, 768, 1440]) {
  await page.setViewportSize({ width: width, height: 900 });
  await page.waitForTimeout(200);
  // A fixed-dimension poster is exempt below its own width (SKILL.md principle 5),
  // but only if its body really keeps that width here: a responsive body can
  // measure a poster size at 1440px too.
  if (format === 'poster' && width < posterWidth &&
      await page.evaluate(function () { return document.body.getBoundingClientRect().width; }) >= posterWidth - 1) {
    report('no-overflow-' + width, null, 'fixed ' + posterWidth + 'px poster');
    continue;
  }
  await check('no-overflow-' + width, function () {
    return page.evaluate(function (vw) {
      var sw = document.documentElement.scrollWidth;
      if (sw <= vw) return [true];
      // Name the element reaching furthest right outside any clipping box,
      // so the fix has somewhere to start.
      var worst = null;
      var right = 0;
      for (var el of document.body.querySelectorAll('*')) {
        var r = el.getBoundingClientRect().right;
        if (r <= right) continue;
        var a = el.parentElement;
        while (a && a !== document.body && getComputedStyle(a).overflowX === 'visible') a = a.parentElement;
        if (!a || a === document.body) { right = r; worst = el; }
      }
      var name = worst ? worst.tagName.toLowerCase() + (worst.id ? '#' + worst.id : '') +
        (worst.classList.length ? '.' + [...worst.classList].join('.') : '') : '?';
      return [false, 'scrollWidth ' + sw + 'px > ' + vw + 'px (widest: ' + name + ' to ' + Math.round(right) + 'px)'];
    }, width);
  });
}

if (profile === 'viz') {
  // Transitions would let the next getComputedStyle read the old theme.
  await page.addStyleTag({ content: '*, *::before, *::after { transition: none !important; }' });
  var hasToggle = await page.evaluate(function () {
    return typeof window.cycleTheme === 'function' || !!document.querySelector('.theme-toggle');
  });
  if (!hasToggle) {
    // verify-html.sh already fails a viz page with no cycleTheme(); do not count it twice.
    report('theme-toggle-works', null, 'no cycleTheme() or theme button');
    report('theme-colors-distinct', null, 'no theme toggle');
  } else {
    await check('theme-toggle-works', function () {
      return page.evaluate(function () {
        var html = document.documentElement;
        var before = html.className;
        // A visible .theme-toggle is what a user clicks; else the page's cycleTheme().
        var btn = document.querySelector('.theme-toggle');
        var click = btn && (btn.checkVisibility() || typeof window.cycleTheme !== 'function');
        if (click) btn.click(); else window.cycleTheme();
        var after = html.className;
        html.className = before;
        return [before !== after, 'html class unchanged after ' + (click ? 'clicking .theme-toggle' : 'cycleTheme()') + ': "' + before + '"'];
      });
    });
    await check('theme-colors-distinct', function () {
      return page.evaluate(function () {
        var html = document.documentElement;
        var start = html.className;
        // Strip every theme-* class (a three-state toggle can leave theme-auto).
        var base = start.replace(/(^|\s)theme-\S+/g, ' ');
        var c = {};
        for (var th of ['light', 'dark']) {
          html.className = (base + ' theme-' + th).trim();
          var bg = getComputedStyle(document.body).backgroundColor;
          if (bg === 'rgba(0, 0, 0, 0)') bg = getComputedStyle(html).backgroundColor;
          c[th] = { bg: bg, text: getComputedStyle(document.body).color };
        }
        html.className = start;
        var same = ['light', 'dark'].filter(function (th) { return c[th].bg === c[th].text; });
        if (same.length) return [false, same.join('+') + ' theme background equals its text color (' + c[same[0]].text + ')'];
        return [c.light.bg !== c.dark.bg, 'theme-light and theme-dark backgrounds are both ' + c.light.bg];
      });
    });
  }

  await check('chart-container-dimensions', function () {
    return page.evaluate(function () {
      if (typeof Chart === 'undefined' || !Chart.getChart) return [null, 'no Chart.js'];
      var charts = [...document.querySelectorAll('canvas')].map(function (cv) { return Chart.getChart(cv); }).filter(Boolean);
      if (!charts.length) return [null, 'no Chart.js charts'];
      var small = [];
      charts.forEach(function (ch, i) {
        var box = ch.canvas.parentElement;
        // display:none (an inactive slide or tab) has no box to measure.
        if (box.getClientRects().length && box.getBoundingClientRect().height < 300) {
          small.push('chart ' + (i + 1) + ' container ' + Math.round(box.getBoundingClientRect().height) + 'px');
        }
      });
      return [small.length === 0, small.join('; ') + ' (need >= 300px)'];
    });
  });
  await check('chart-tooltips-enabled', function () {
    return page.evaluate(function () {
      if (typeof Chart === 'undefined' || !Chart.getChart) return [null, 'no Chart.js'];
      var charts = [...document.querySelectorAll('canvas')].map(function (cv) { return Chart.getChart(cv); }).filter(Boolean);
      if (!charts.length) return [null, 'no Chart.js charts'];
      var off = charts.filter(function (ch) {
        return ch.options.plugins && ch.options.plugins.tooltip && ch.options.plugins.tooltip.enabled === false;
      }).length;
      return [off === 0, off + ' of ' + charts.length + ' charts disable tooltips'];
    });
  });

  await check('section-spacing', function () {
    return page.evaluate(function (format) {
      // Deck slides are stacked or absolutely placed, not a vertical flow.
      if (format === 'slide-deck') return [null, 'slide deck'];
      // Outermost visible sections only: a nested one is part of its parent.
      var sections = [...document.querySelectorAll('section')].filter(function (el) {
        return !el.parentElement.closest('section') && el.getClientRects().length;
      });
      // Only pairs stacked one under the other; side-by-side sections in a row are not spacing.
      var pairs = [];
      for (var i = 1; i < sections.length; i++) {
        var a = sections[i - 1].getBoundingClientRect();
        var b = sections[i].getBoundingClientRect();
        if (b.top >= a.bottom - 2 && b.left < a.right && a.left < b.right) {
          pairs.push([sections[i - 1], sections[i], Math.round(b.top - a.bottom)]);
        }
      }
      if (!pairs.length) return [null, 'no vertically stacked <section> pairs'];
      // 0.4.0's fallback: a section's own margin + padding counts as spacing.
      // Both sections around a short gap need it, so two touching unpadded
      // sections cannot pass.
      var own = function (el) {
        var st = getComputedStyle(el);
        return parseFloat(st.marginTop) + parseFloat(st.paddingTop) +
          parseFloat(st.marginBottom) + parseFloat(st.paddingBottom) >= 48;
      };
      var bad = pairs.filter(function (p) { return p[2] < 48 && !(own(p[0]) && own(p[1])); });
      return [bad.length === 0, 'gaps ' + bad.map(function (p) { return p[2]; }).join('px, ') +
        'px between unpadded sections (need >= 48px)'];
    }, format);
  });

  await check('card-padding', function () {
    return page.evaluate(function () {
      var cards = [...document.querySelectorAll('.card')];
      if (!cards.length) return [null, 'no .card elements'];
      // sizing-rules.md: timeline cards 20px, every other card 24px.
      var thin = cards.filter(function (el) {
        var st = getComputedStyle(el);
        return Math.min(parseFloat(st.paddingTop), parseFloat(st.paddingRight),
          parseFloat(st.paddingBottom), parseFloat(st.paddingLeft)) < (el.closest('[class*="timeline"]') ? 20 : 24);
      });
      return [thin.length === 0, thin.length + ' of ' + cards.length +
        ' cards under minimum padding (need >= 24px, >= 20px inside a timeline)'];
    });
  });
} else {
  await check('canvas-and-visible-slide', async function () {
    return page.evaluate(function () {
      var slides = [...document.querySelectorAll('section.slide')];
      var visible = slides.filter(function (s) { return getComputedStyle(s).display !== 'none'; });
      var bad = slides.filter(function (s) { return parseFloat(getComputedStyle(s).width) !== 1280 || parseFloat(getComputedStyle(s).height) !== 720; });
      return [slides.length > 0 && visible.length === 1 && bad.length === 0,
        slides.length + ' slides, ' + visible.length + ' visible, ' + bad.length + ' with wrong dimensions'];
    });
  });
  await check('numeric-hash', async function () {
    return page.evaluate(function () {
      var slides = [...document.querySelectorAll('section.slide')];
      if (slides.length < 2) return [true, 'single-slide deck has no second slide'];
      var originalHash = location.hash;
      location.hash = '#2';
      return new Promise(function (resolve) { setTimeout(function () {
        var visible = slides.filter(function (s) { return getComputedStyle(s).display !== 'none'; });
        var passed = visible.length === 1 && visible[0] === slides[1];
        location.hash = originalHash;
        resolve([passed, passed ? '#2 selects slide 2' : '#2 did not select slide 2']);
      }, 100); });
    });
  });
  await check('content-fits', async function () {
    return page.evaluate(function () {
      var slides = [...document.querySelectorAll('section.slide')];
      var overflow = slides.filter(function (s) { var hidden = s.hidden; s.hidden = false; var bad = s.scrollHeight > s.clientHeight + 1 || s.scrollWidth > s.clientWidth + 1; s.hidden = hidden; return bad; });
      return [overflow.length === 0, overflow.length + ' visible slide(s) overflow'];
    });
  });
  await page.emulateMedia({ media: 'print' });
  await check('print-shows-slides-hides-controls', function () {
    return page.evaluate(function () {
      var slides = [...document.querySelectorAll('section.slide')];
      var hidden = slides.filter(function (s) { return getComputedStyle(s).display === 'none'; });
      var controls = [...document.querySelectorAll('.deck-controls')];
      var shown = controls.filter(function (s) { return getComputedStyle(s).display !== 'none'; });
      return [slides.length > 0 && hidden.length === 0 && shown.length === 0,
        hidden.length + ' slides hidden, ' + shown.length + ' controls visible in print'];
    });
  });
}

// Reported last so errors thrown during the checks (an onThemeChange rebuild in
// a timer, a resize handler) are counted, not just those on load.
await page.waitForTimeout(300);
// A request that failed during the checks (an image on resize, a print-only font)
// is this environment's fault: its own console line is not held against the page.
var pageErrors = errors.filter(function (e) { return !netFailedUrls.has(e.url); }).map(function (e) { return e.text; });
report('zero-console-errors', pageErrors.length === 0, pageErrors.length + ' error(s): ' + pageErrors.slice(0, 3).join('; '));
// Every check passed but a fetch failed on the way: not judged (exit 3). A FAIL
// above, a page console error included, still exits 1, with the failure noted.
if (failed === 0) await skipIfOffline(false);
else if (netFailed.length) {
  console.log('[NOTE] network: ' + netFailed.length + ' external request(s) failed during the checks, first: ' +
    netFailed[0] + '; a FAIL above may come from that missing resource.');
}

await browser.close();
var total = passed + failed;
if (failed === 0) {
  console.log('[OK] render-check ' + profile + ': ' + passed + '/' + total + ' passed');
  process.exit(0);
}
console.log('[FAIL] render-check ' + profile + ': ' + failed + ' of ' + total + ' failed');
process.exit(1);
