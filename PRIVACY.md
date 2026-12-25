# Privacy Policy

**Last updated:** 2026-12-25

Whittle is a local macOS app. It has no accounts and collects no telemetry.

## What data leaves your Mac

Whittle makes a network request of its own **only** in these cases:

| Destination | When | What is sent | Why |
| --- | --- | --- | --- |
| Google Decisions API (`generativelanguage.googleapis.com`) | Only after you add your own Google AI Studio API key, keep the cloud toggle on, and click **Suggest** for a group | Re-encoded JPEG copies (long edge ≤ 1600 px) of that group's photos, the rubric prompt text, and your API key in the `x-goog-api-key` header | To score the group and propose keepers |
| Apple iCloud Photos | When a photo you are scanning or reviewing exists only in iCloud | PhotoKit's normal asset request (your Apple Account) | To download a copy so it can be displayed and analysed |

Nothing is sent when you only scan, group, or review photos manually.

Not sent to Google: originals, filenames, Photos identifiers, location metadata,
camera EXIF, or your review decisions. Each JPEG copy is re-encoded from the
decoded pixels. Google processes the request under the
[Google API terms](https://ai.google.dev/gemini-api/terms) applicable to your
API key; use a paid-tier project if you do not want Google to use free-tier
submissions to improve its products.

## What we collect

Nothing. Whittle contains no analytics, crash reporting, or update-check code
and sends no usage events, device identifiers, or IP addresses to the
developer. The project website (`whittle.builditwithai.xyz`) is a static
Cloudflare Worker that stores nothing; Cloudflare may keep standard short-lived
request logs for security as any web host does.

## Your API key

Your Google AI Studio API key works for the current session in memory only. If
you press Save to Keychain in AI settings, it is stored in the macOS Keychain
on this Mac (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`) and read back only
when you click Suggest. Whittle never touches the Keychain at launch, and you
can remove the saved key in AI settings at any time. In both cases the key is
sent only to Google over HTTPS. The app displays at most its last four
characters, keeps those four in its preferences for the saved-key badge, and
never logs the key.

## Your photos and deletions

Photo access is used to read and group photos and to delete photos you
explicitly mark. Deletion requires your click plus macOS's own confirmation, and
photos go to Photos' Recently Deleted for about 30 days.

## Your choices

- Cloud suggestions are off by default until you allow them; you can turn them
  off at any time in AI settings.
- Remove your API key at any time in AI settings.
- Revoke Photos access in **System Settings → Privacy & Security → Photos**.

## Contact

For privacy questions, open an issue on the public repository or use the
security reporting channel in [SECURITY.md](SECURITY.md).
