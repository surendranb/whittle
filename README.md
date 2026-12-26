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
[![Release](https://img.shields.io/github/v/release/surendranb/whittle?label=release)](https://github.com/surendranb/whittle/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/surendranb/whittle/total)](https://github.com/surendranb/whittle/releases/latest)

[**Download 0.2.0**](https://github.com/surendranb/whittle/releases/latest) · [Install](#install) · [How it works](#how-it-works) · [Privacy](#privacy) · [Development](#development)

<img src="docs/assets/screenshot.png" width="820" alt="Whittle showing a group of similar photos with keeper suggestions and reason chips">

</div>

---

## Screenshots

<img src="docs/assets/screenshot.png" width="780" alt="Whittle: a group of four similar photos with the suggested keeper, reason chips, best-of-group badge and verdict">

<img src="docs/assets/why-panel.png" width="640" alt="The Why? panel: scores, named defects, redundancy and pairwise evidence behind the suggestion">

<img src="docs/assets/how-decisions-are-made.png" width="640" alt="How decisions are made: the in-app explanation of criteria, sent data and keeper selection">

## The problem

You take a dozen photos while doing something — a few seconds apart, all
slightly different. You mean to keep two or three and delete the rest. You
never get around to it, so they pile up, gigabyte by gigabyte.

Whittle finds those similar shots, shows them side by side, and proposes which
ones are worth keeping. Your only job is agreeing or adjusting.

## Install

**Requirements:** macOS 14 Sonoma or later, Apple Silicon or Intel Mac. No
Xcode or developer tools are needed to run the app.

Homebrew (once the cask is published):

```bash
brew install --cask whittle
```

Or [**download the latest release**](https://github.com/surendranb/whittle/releases/latest)
(`Whittle-0.2.0.dmg` or `Whittle-0.2.0.zip`, universal Apple Silicon + Intel). Open the DMG and drag
`Whittle.app` into Applications (or unzip the zip). This release is ad-hoc signed and not yet
notarized (no Developer ID certificate yet), so on first launch use
right-click → **Open**, or allow it in System Settings → Privacy & Security →
**Open Anyway**. You can verify a download before opening it:

```bash
shasum -a 256 Whittle-<version>.zip   # compare with the .sha256 in the release
```

## How you use it

1. **Scan** a date range → groups of visually similar photos appear in the
   sidebar. Scanning is native (Vision feature-prints), works offline, and
   needs no API key. Similar shots group together regardless of when they
   were taken.
2. **Suggest** — one click sends that group's photo copies to Google's
   **Decisions API** (`gemini-decision-2`). In one request the model scores
   each photo on a fixed technical rubric, names likely defects, compares every
   pair for redundancy (and, where the question budget allows, distinctness
   and pairwise preference), and picks the best single photo; Whittle's code
   then selects a keeper set. There is no required keeper count: redundant
   weak shots are dropped, distinct moments both survive. **Why?** shows every
   score, named defect, pairwise answer and the reason each photo was kept or
   dropped.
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
                                   └─▶ Decisions API (gemini-decision-2),
                                       one request ≤ 1,000 questions, tiered by
                                       group size so small groups get everything:
                                        · 4 technical scores per photo (0–2):
                                          focus, exposure, visibility, moment
                                        · 1 subjective composition score
                                          (display-only)
                                        · named-defect yes/no per photo:
                                          motion blur, missed focus, blown
                                          highlights, crushed shadows, subject
                                          cropped, subject obstructed, closed eyes
                                        · pairwise redundancy (every pair)
                                        · pairwise distinctness + preference
                                          (every pair when the budget fits,
                                          otherwise the closest burst pairs)
                                        · best-in-group choice (second opinion)
                                        └─▶ keeper selection in app code:
                                            keep a photo unless confidently
                                            redundant with an already-kept one
                                             └─▶ YOU decide → PhotoKit delete
                                                 (macOS confirms)
```

- **Grouping is deterministic and native** — no model involved, works offline.
- **One typed decision request per group** — calibrated probabilities, zero
  generated text, no parsing of model prose.
- **Selection is plain code** with explicit thresholds: a photo is dropped
  only when the pair's own interchangeability answer is decisive (probability
  ≥ 0.75) and an already-kept photo's technical scores rank it at least as
  high. Composition is subjective and never affects the suggestion; named
  defects, distinctness, preference and best-of-group are evidence shown in
  **Why?**, not automatic rules (preference only breaks an exact technical
  score tie). Thresholds are experimental product defaults, not calibrated
  accuracy guarantees.
- **Tiered question budget** — the Decisions API accepts up to 1,000
  questions per request. Groups up to 22 photos get every question type for
  every pair; larger groups keep all-pair redundancy, the technical scores and
  best-in-group, then fill the remaining budget in a fixed order (pairwise
  preference, named defects, distinctness, composition) so no request exceeds
  the limit.
- The rubric is fixed. It does not prefer smiles, camera-facing poses, or any
  particular taste — only technical usability and distinct content.
- **In the app**, *Help → How Decisions Are Made* (also linked from AI
  settings) explains these steps with the live thresholds.

## Privacy

Full policy: [PRIVACY.md](PRIVACY.md).

### What data leaves your Mac

- **Nothing** during scanning, grouping, manual review, or deletion.
- **On Suggest only**: if you have stored a Google AI Studio API key and left
  cloud suggestions enabled, clicking Suggest sends re-encoded JPEG copies (at
  most 1600 px) of that group to Google's Decisions API, with your key in the
  request header. No originals, filenames, Photos identifiers, location
  metadata, EXIF, or decisions are sent. Google handles the request under its
  API terms — use a paid-tier project for personal photos if you do not want
  free-tier data used to improve its products.
- **iCloud Photos**: if an original lives only in iCloud, macOS downloads it
  through PhotoKit so it can be displayed or analysed. That traffic is between
  you and Apple.
- **No telemetry**: no analytics, crash reporting, or update checks. The
  project website is a static Cloudflare Worker with no storage or scripts.

Your API key works for the current session in memory only. If you press Save
to Keychain in AI settings, it is stored in the macOS Keychain
(`WhenUnlockedThisDeviceOnly`) and read back only when you click Suggest;
Whittle never touches the Keychain at launch, and you can remove the saved key
at any time. In both cases the key is sent only to Google over HTTPS, is never
logged, and is never displayed beyond its last four characters.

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

Product principles in [PRODUCT.md](PRODUCT.md). Release steps are in
[docs/RELEASING.md](docs/RELEASING.md), and the public website lives in
`whittle-worker/` (`npm`-free static assets served by a Cloudflare Worker).

## Roadmap

- Calibrate the redundancy/confidence thresholds on labelled sample sets.
- App Sandbox hardening pass.
- Feedback loops — learn from accept/override decisions (on-device only).

## Contributing

Issues and PRs welcome — especially real-world reports where the suggested
keeper set felt wrong (that's eval gold). See [CONTRIBUTING.md](CONTRIBUTING.md),
[CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md), and [SECURITY.md](SECURITY.md). Keep
PRs small and run `./test.sh` and `./build.sh`.

## License and assets

Code is [MIT](LICENSE) © 2026 Surendran Balachandran (BuildItWithAI). The app
icon, logo, and screenshots in `Resources/` and `docs/assets/` are original
project assets released under the same MIT license. There are no bundled
third-party libraries, fonts, or models; the app links only Apple system
frameworks (SwiftUI, Photos, Vision, Security). The Xcode/SFM system font is
provided by macOS.

---

<div align="center">

A **[BuildItWithAI](https://builditwithai.xyz)** studio project — *learning AI through building & sharing.*

</div>
