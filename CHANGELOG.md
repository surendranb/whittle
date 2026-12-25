# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and this project uses
[Semantic Versioning](https://semver.org/).

## [Unreleased]

## [0.1.0] - 2026-12-25

First public release.

### Added
- On-device visual grouping of similar photos with Apple's Vision framework.
- Optional Google AI Studio ("Gemini Decision 2") suggestions using the user's
  own API key, kept in memory for the session or, on explicit opt-in, saved to
  the macOS Keychain and read back only when Suggest needs it.
- Keyboard-first review flow (accept suggestion, keep, discard, zoom) with
  deletion only after explicit user action and macOS confirmation.
- Universal macOS 14+ build script, notarization release script and CI.
- Privacy policy, security policy, and contribution guidelines.

### Security
- No telemetry or analytics in the app; the public worker is a static site.
- API key is sent only to Google over HTTPS and never logged or displayed.
- Release builds are signed with Developer ID, hardened runtime, notarized and
  stapled.
