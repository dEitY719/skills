# Presentation deck skeleton

Copy the complete HTML block and replace `YOUR TITLE HERE` and `YOUR SLIDES HERE` with real content. Each slide is a uniquely identified `<section class="slide">` with its own heading. Keep the inline runtime and styles. Use the source strip and accessible matrix patterns below. The stage is 1280×720; design content inside the canvas, without viewport units. Do not navigate on content clicks.

```html
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>YOUR TITLE HERE</title>
<style>
* { box-sizing: border-box; }
html, body { margin: 0; width: 100%; height: 100%; overflow: hidden; }
body { background: #e5e7eb; font-family: system-ui, sans-serif; color: #17202a; }
.deck-stage { position: absolute; width: 1280px; height: 720px; transform-origin: top left; }
.slide { width: 1280px; height: 720px; padding: 72px 80px; background: #fff; overflow: hidden; }
.slide[hidden] { display: none !important; }
.slide h1, .slide h2 { font-size: 64px; line-height: 1.08; margin: 0 0 32px; }
.slide p, .slide li, .slide td, .slide th { font-size: 26px; line-height: 1.35; }
.slide__sources { margin-top: 24px; font-size: 18px; }
.matrix { border-collapse: collapse; width: 100%; }
.matrix th, .matrix td { padding: 8px; text-align: left; }
.use-dot { font-weight: bold; }
.sr-only, .usage-list { position: absolute; width: 1px; height: 1px; padding: 0; margin: -1px; overflow: hidden; clip-path: inset(50%); white-space: nowrap; border: 0; }
.deck-controls { position: fixed; bottom: 12px; left: 50%; transform: translateX(-50%); display: flex; gap: 8px; align-items: center; padding: 8px; background: rgba(128,128,128,.22); border-radius: 8px; }
.deck-controls button, .deck-controls select { color: inherit; font: inherit; }
.deck-progress { width: 110px; height: 5px; background: rgba(128,128,128,.35); }
.deck-progress span { display: block; height: 100%; background: currentColor; }
@page { size: 1280px 720px; margin: 0; }
@media print {
  html, body { width: auto; height: auto; overflow: visible; }
  .deck-stage { position: static; width: auto; height: auto; transform: none !important; }
  .slide, .slide[hidden] { display: block !important; break-after: page; }
  .slide:last-child { break-after: auto; }
  .deck-controls { display: none !important; }
}
</style>
</head>
<body>
<main class="deck-stage">
YOUR SLIDES HERE
</main>
<nav class="deck-controls" aria-label="Presentation controls">
  <button type="button" data-deck-prev aria-label="Previous slide">Previous</button>
  <button type="button" data-deck-next aria-label="Next slide">Next</button>
  <label>Contents <select data-deck-toc></select></label>
  <span data-deck-count aria-live="polite"></span>
  <span class="deck-progress" aria-hidden="true"><span data-deck-progress></span></span>
</nav>
<script>
(function () {
  var stage = document.querySelector('.deck-stage');
  var slides = Array.from(document.querySelectorAll('section.slide'));
  var prev = document.querySelector('[data-deck-prev]');
  var next = document.querySelector('[data-deck-next]');
  var toc = document.querySelector('[data-deck-toc]');
  var count = document.querySelector('[data-deck-count]');
  var progress = document.querySelector('[data-deck-progress]');
  var index = 0;
  if (!slides.length) return;
  slides.forEach(function (slide, i) {
    var option = document.createElement('option');
    var heading = slide.querySelector('h1,h2,h3,h4,h5,h6');
    option.value = i;
    option.textContent = (i + 1) + '. ' + (heading ? heading.textContent : 'Slide ' + (i + 1));
    toc.appendChild(option);
  });
  function show(i, updateHash) {
    index = Math.max(0, Math.min(slides.length - 1, i));
    slides.forEach(function (slide, j) { slide.hidden = j !== index; });
    prev.disabled = index === 0;
    next.disabled = index === slides.length - 1;
    toc.value = String(index);
    count.textContent = (index + 1) + ' / ' + slides.length;
    progress.style.width = ((index + 1) / slides.length * 100) + '%';
    if (updateHash) history.replaceState(null, '', '#' + (index + 1));
  }
  function fromHash() {
    var match = location.hash.match(/^#([1-9][0-9]*)$/);
    show(match ? Number(match[1]) - 1 : 0, false);
  }
  function resize() {
    var scale = Math.min(innerWidth / 1280, innerHeight / 720);
    stage.style.transform = 'scale(' + scale + ')';
    stage.style.left = ((innerWidth - 1280 * scale) / 2) + 'px';
    stage.style.top = ((innerHeight - 720 * scale) / 2) + 'px';
  }
  prev.addEventListener('click', function () { show(index - 1, true); });
  next.addEventListener('click', function () { show(index + 1, true); });
  toc.addEventListener('change', function () { show(Number(toc.value), true); });
  document.addEventListener('keydown', function (event) {
    if (event.altKey || event.ctrlKey || event.metaKey || /^(INPUT|TEXTAREA)$/.test(event.target.tagName) || (event.target.tagName === 'SELECT' && (event.key === 'ArrowLeft' || event.key === 'ArrowRight' || event.key === ' ')) || (event.target.tagName === 'BUTTON' && event.key === ' ') || event.target.isContentEditable) return;
    var target = index;
    if (event.key === 'ArrowRight' || event.key === ' ' || event.key === 'PageDown') target++;
    else if (event.key === 'ArrowLeft' || event.key === 'PageUp') target--;
    else if (event.key === 'Home') target = 0;
    else if (event.key === 'End') target = slides.length - 1;
    else return;
    event.preventDefault(); show(target, true);
  });
  addEventListener('hashchange', fromHash);
  addEventListener('resize', resize);
  fromHash(); resize();
}());
</script>
</body>
</html>
```

## Curation patterns

Put the source strip at the end of the slide, after its content:

```html
<footer class="slide__sources"><a href="https://example.com/source" target="_blank" rel="noopener noreferrer">Source</a></footer>
```

For a membership matrix, pair the visible table with a visually hidden equivalent list:

```html
<table class="matrix"><thead><tr><th>Task</th><th>Asset</th></tr></thead><tbody><tr><th scope="row">Task</th><td><span class="use-dot" role="img" aria-label="Used">●</span></td></tr></tbody></table>
<ul class="usage-list"><li>Task: Asset</li></ul>
```

Use actual source labels and citations; the example URL is illustrative only.
