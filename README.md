<div align="center">

<img src="docs/assets/icon.png" width="128" alt="Whittle icon">

# Whittle

**Keep the best few. Let go of the rest.**

A native macOS app that groups visually similar photos in your library, scores
them with **Gemini Decision 2**, and suggests a small keeper set — you make
every decision, it just makes them faster.

[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black?logo=apple)](https://github.com/surendranb/whittle/releases)
[![Swift](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)](Sources)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

[How it works](#how-it-works) · [Privacy](#privacy) · [Development](#development)

<img src="docs/assets/screenshot.png" width="720" alt="Whittle showing groups of similar photos">

</div>

---

## The problem

You take a dozen photos while doing something — a few seconds apart, all
slightly different. You mean to keep two or three and delete the rest. You
never get around to it, so they pile up, gigabyte by gigabyte.

Whittle finds those similar shots, shows them side by side, and proposes which
ones are worth keeping. Your only job is agreeing or adjusting.

## How you use it

1. **Scan** a date range → groups of visually similar photos appear in the
   sidebar. Scanning is native (Vision feature-prints), works offline, and
   needs no API key. Similar shots group together regardless of when they
   were taken.
2. **Suggest** — one click sends that group's photo copies to Google's
   **Decisions API** (`gemini-decision-2`). The model scores every photo on a
   fixed technical rubric and every pair for redundancy; Whittle's code then
   selects a keeper set. There is no required keeper count: redundant weak
   shots are dropped, distinct moments both survive.
3. **Decide** — `A` accepts the suggested set (keep it, mark the rest as
   discards). Arrow keys move, Space zooms, ⏎ keeps, ⌫ discards. Uncertain
   results are flagged "keep all for now" instead of forcing a winner.
4. **Delete** — one button, then *macOS itself* asks you to confirm. Deleted
   photos sit in Photos' Recently Deleted for about 30 days.

The app never marks or deletes anything on its own. The model only proposes.

## How it works

```
Photos library ──PhotoKit──▶ visual grouping (Vision feature-prints)
                              └─▶ groups (≥2 photos)
                                   └─▶ Decisions API (gemini-decision-2):
                                        · 4 rubric scores per photo (0–2):
                                          focus, exposure, visibility, blinks
                                        · pairwise redundancy probability
                                        └─▶ keeper selection in app code:
                                            keep a photo unless confidently
                                            redundant with an already-kept one
                                             └─▶ YOU decide → PhotoKit delete
                                                 (macOS confirms)
```

- **Grouping is deterministic and native** — no model involved, works offline.
- **One typed decision request per group** — calibrated probabilities, zero
  generated text, no parsing of model prose.
- **Selection is plain code** with explicit thresholds: photos are dropped
  only when both copies of the pair are confidently scored and clearly
  interchangeable. Thresholds are experimental product defaults, not
  calibrated accuracy guarantees.
- The rubric is fixed. It does not prefer smiles, camera-facing poses, or any
  particular taste — only technical usability and distinct content.

## Privacy

- **Scanning and manual review stay entirely on your Mac** and need no key.
- Cloud suggestions are opt-in: you store a Google AI Studio API key in the
  **Keychain** and keep the "allow sending photo copies to Google" toggle on.
  Clicking Suggest sends re-encoded photo copies (up to 1600 px) to Google —
  no Photos identifiers, filenames, location metadata, or decisions.
- Use a **paid-tier** API project for personal photos. Google's free-tier
  terms allow data use to improve its products; paid-tier terms differ.
- No app telemetry.

## Development

No Xcode required — the Command Line Tools are enough:

```bash
./build.sh          # → .build/Whittle.app
open .build/Whittle.app
./test.sh           # grouping + rubric/selection unit tests
```

Want to check the model against your own judgement? Export a set of similar
photos to a folder and run the standalone eval — it mirrors the app's exact
request and selection logic, then writes an HTML report comparing its keeper
set with yours:

```bash
GEMINI_API_KEY=... python3 eval/judge_eval.py --dir ~/Desktop/my-group --keep 1,4
```

Product principles in [PRODUCT.md](PRODUCT.md).

## Roadmap

- Calibrate the redundancy/confidence thresholds on labelled sample sets.
- Signed & notarized builds.
- Feedback loops — learn from accept/override decisions.

## Contributing

Issues and PRs welcome — especially real-world reports where the suggested
keeper set felt wrong (that's eval gold). Keep PRs small and run `./test.sh`.

## License

[MIT](LICENSE) © 2026 Surendran Balachandran

---

<div align="center">

A **[BuildItWithAI](https://builditwithai.xyz)** studio project — *learning AI through building & sharing.*

</div>
