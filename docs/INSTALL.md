# Installing Whittle

Whittle requires **macOS 14 Sonoma or later** on an **Apple Silicon or Intel
Mac**. It is a universal binary with no runtime dependencies.

## Homebrew

```bash
brew install --cask whittle
```

## Manual install

1. Download `Whittle-<version>.zip` from the
   [latest release](https://github.com/surendranb/whittle/releases/latest).
2. Verify it (optional but recommended):

   ```bash
   shasum -a 256 Whittle-<version>.zip
   ```

   Compare with the `.sha256` file attached to the same release.
3. Unzip and drag `Whittle.app` to `/Applications`.
4. Open it. Releases are Developer ID-signed, notarized and stapled, so
   Gatekeeper should launch it without a warning.

## First run

Whittle asks for access to your Photos library. It only reads photos to group
them; nothing is deleted until you mark photos and confirm, first in Whittle and
then in macOS's own prompt.

Cloud suggestions are optional. To use them, open **AI settings**, paste a
Google AI Studio API key. It works for the current session right away; press
**Save to Keychain** if you want Whittle to remember it (stored in the macOS
Keychain and read back only when you click Suggest). Keep the "Allow
sending photo copies to Google" toggle on. Clicking **Suggest** sends small
JPEG copies of that group to Google's Decisions API. Scanning and manual review
work without a key.

## Uninstall

Remove your API key from AI settings first, then quit Whittle and move
`Whittle.app` to the Trash. Preferences live in
`~/Library/Preferences/com.surendran.whittle.plist`. A session-only API key is
cleared when Whittle quits; a saved key lives in Keychain Access under service
`com.surendran.whittle`.

## Verifying a build

```bash
codesign --verify --deep --strict --verbose=2 /Applications/Whittle.app
spctl --assess --type execute --verbose=2 /Applications/Whittle.app
xcrun stapler validate /Applications/Whittle.app
```
