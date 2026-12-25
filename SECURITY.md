# Security Policy

## Reporting a vulnerability

Please do not open a public issue for security problems. Use GitHub's private
reporting: **Security tab → "Report a vulnerability"** on this repository. If
that is unavailable, contact the maintainer privately through their GitHub
profile. You will get a first response within 7 days.

## Scope

Whittle is a local macOS app with no developer-operated backend and no accounts.
The app can talk to:

- **Google's Decisions API** (`https://generativelanguage.googleapis.com`), only
  after the user stores their own API key, enables cloud suggestions, and clicks
  **Suggest**;
- **Apple iCloud Photos**, via PhotoKit, when an asset is not stored locally;
- **the project website** (`https://whittle.builditwithai.xyz`) only if the user
  opens the privacy page link in a browser — the app itself does not call it.

The Cloudflare Worker in `whittle-worker/` is a static site server. It
has no storage, no analytics, and no secrets.

## Handling of keys and photos

- The user's Google AI Studio API key is stored in the macOS Keychain with
  `kSecAttrAccessibleWhenUnlockedThisDeviceOnly` and sent only to Google over
  HTTPS (TLS 1.2+, ephemeral session, no cookies or disk cache).
- Photo copies sent for a suggestion are re-encoded JPEGs with no filenames,
  Photos identifiers, location metadata, or EXIF.
- The app writes no logs containing keys, photo data, or personal information.

Reports we care about most: anything that lets photos or the API key leave the
Mac without clear user intent, anything that exposes the key, and anything that
deletes photos without explicit confirmation.

## Hardening stance

- Release builds are signed with a Developer ID, hardened runtime enabled, and
  notarized and stapled by Apple.
- The app is **not App Sandboxed** in 0.1.x: it is distributed outside the Mac
  App Store and needs only PhotoKit and Keychain access, which macOS gates with
  TCC. Sandboxing is tracked for a future release; see `docs/RELEASING.md`.
- Info.plist contains an accurate `NSPhotoLibraryUsageDescription`; no other
  privacy-sensitive usage descriptions are needed.

## Supported versions

Only the latest release is supported. Fixes ship as a new release.
