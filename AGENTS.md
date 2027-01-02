# Working rules for agents in this repo

## Evidence for claims

- **Verified means observed.** A "met", "verified", "fixed" or "done" claim about the UI requires a walked flow on one built app at min, default, wide, half-screen and full-screen sizes, with screenshots that were actually opened and checked; a claim about decision logic requires the eval output from a real run.
- No percentage or metric comes from reading code. Derive it from a run you can point to (test output, eval output, log, or captured API reply).
- Explain model behaviour only from the run's logged scores or probabilities; never from an expectation about what the model "probably" answered.
- Threshold or selection changes ship with tests in `Tests/main.swift` and a matching update in `eval/judge_eval.py`.

## Public images

- Public screenshots and README assets are window captures only (`screencapture -l <windowID>` or a window-only crop): no desktop, Dock, menu bar notifications, other apps, sidebar thumbnails with personal content, or faces.
- The Captain opens the final asset before it is committed; an unchecked crop is not committed.
- Sidebar or list thumbnails with personal content are blurred or excluded.

## Build and verify

- `./test.sh` for the core tests, `./build.sh` for the universal app; both must be green before a commit is called done.
- No Keychain access at launch; a macOS permission prompt only follows an explicit user action.
