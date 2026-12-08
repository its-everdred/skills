# The visual board (what the user looks at while talking)

The user listens to the voice model and glances at a screen. They won't read paragraphs, so the board shows
the same content as the brief in shapes: verdict, numbers, bars, small diagrams and real screenshots. Cards are
numbered like the brief's questions, so "question 3" on the call matches card 3 on screen.

## Rules
- **Mirror the brief.** Same verdict, same one-minute lines, same question numbers and recommendations. The board
  adds no claims the brief lacks.
- **One glance per card.** A title as the question, a "Recommended" line, at most 3 short points, then a visual.
- **Show the real thing.** Screenshots of what shipped and what's broken (live build, phone size first), review items
  the user will discuss (thumbnails, numbered), and before/after or target/live pairs. Compress to ≤720 px wide JPEGs.
  Label test builds as such, with their date.
- **Draw numbers, don't list them.** Use progress bars for done/total, bars for comparisons and counts (put the
  sample size and hardware in the caption when comparing timings), and flows for orders (model fallback, restart
  order, who does what).
- **Colour = state:** good (done/healthy), warn (at risk), bad (broken/blocking), info (neutral), mute (parked).
- **Sections:** talk now (the 5–7 voice questions), for later, the review items (e.g. pages to judge),
  then shipped/next with images.
- **No links needed.** It's a page the user opens beside the call. Image taps open a full-size view.

## board.json
```json
{
  "title": "Standup board, <date>: <project>",
  "asof": "Matches the voice handoff of <date>. Numbers = handoff question numbers.",
  "verdict": {"label": "Paused | On track | At risk", "tone": "good|warn|bad|info"},
  "lede": ["the one-minute lines"],
  "tiles": [{"value": "3%", "label": "Codex left", "n": 3, "of": 100, "tone": "bad", "note": "resets …"}],
  "sections": [{"title": "Talk through now", "cards": [{
    "n": "1", "title": "Question?", "tone": "info", "rec": "Recommended answer",
    "points": ["≤3 short lines"],
    "visuals": [
      {"type": "bars", "caption": "…", "unit": " h", "max": 10, "rows": [{"label": "…", "value": 4.1, "text": "4.1 h", "tone": "warn", "note": "…"}]},
      {"type": "flow", "caption": "…", "steps": [{"label": "…", "sub": "…", "tone": "good"}]},
      {"type": "images", "size": "s|m|l", "items": [{"src": "media/x.jpg", "caption": "…"}]}
    ]}]}]
}
```
Images live in `media/` beside `board.json`. Render with `python3 scripts/board.py board.json <out-dir>`, screenshot it at
phone width, and publish `index.html` and `media/` as one private page.

## From peers
Ask each peer for its own visuals in the same shape: a `board-<peer>.json` holding its cards, plus its `media/`.
Merge their cards into the matching sections, keeping the question numbers of the combined brief.
