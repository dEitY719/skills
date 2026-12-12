# Presentation contract

1. The canvas is 1280 by 720 pixels. Evidence: the slide rule in deck-skeleton.md fixes both dimensions.
2. The presentation uses local system fonts. Evidence: the skeleton's body font stack starts with system-ui.
3. Every slide has a unique ID. Evidence: the deck verifier checks the IDs.
4. Right Arrow advances one slide. Evidence: the skeleton handles ArrowRight.
5. Left Arrow returns one slide. Evidence: the skeleton handles ArrowLeft.
6. The contents selector uses slide headings. Evidence: the runtime reads each slide's first heading.
7. The progress indicator reflects the current slide. Evidence: the runtime sets its width from the slide index.
8. A numeric URL fragment chooses the starting slide. Evidence: the runtime reads location.hash.
9. Clicking the slide body does not navigate. Evidence: click handlers attach to the control buttons only.
10. Printing displays every slide on a separate page. Evidence: print styles reveal hidden slides and set page breaks.
