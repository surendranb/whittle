# Contributing

Thanks for helping improve Whittle. Issues and pull requests are welcome.

## Ways to contribute

- **Bug reports** — use the issue template and include your macOS version, Mac
  architecture (Apple Silicon or Intel), app version, and steps to reproduce.
  Please do not attach personal photos; describe the group or use synthetic
  images.
- **Feedback on suggestions** — reports where the suggested keeper set felt
  wrong are especially useful. Describe the group and what you would have kept.
- **Pull requests** — keep them small and focused. One behavior change per PR.

## Development setup

Requirements: macOS 14 or later and the Swift 6 Command Line Tools (`xcode-select
--install`). No Xcode project or third-party dependencies are needed.

```bash
./test.sh      # unit tests for grouping and rubric selection
./build.sh     # builds .build/Whittle.app (universal, ad-hoc signed)
open .build/Whittle.app
```

`clt-workaround.sh` masks a stale module map present on some Command Line Tools
installs; it is a no-op on healthy toolchains.

## Guidelines

- Keep scanning and manual review fully on-device; any network call must be
  user-initiated and documented in [PRIVACY.md](PRIVACY.md).
- Never log, transmit, or commit API keys, photo contents, filenames, or
  personal data.
- Do not weaken deletion safeguards: the user must explicitly confirm, and
  deletion goes through PhotoKit (Recently Deleted).
- Add or update tests in `Tests/main.swift` when you change selection logic.
- Match the existing code style (4-space indentation in Swift, no new
  dependencies unless discussed first).
- By contributing, you agree that your contributions are licensed under the
  [MIT License](LICENSE) and that you will follow our
  [Code of Conduct](CODE_OF_CONDUCT.md).

## Security issues

Do not open a public issue. Follow [SECURITY.md](SECURITY.md).
