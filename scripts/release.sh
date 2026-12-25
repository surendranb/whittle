#!/bin/bash
# Builds a universal, Developer ID-signed, notarized, stapled release zip.
#
# Required environment:
#   CODESIGN_IDENTITY        e.g. "Developer ID Application: Your Name (TEAMID)"
#   NOTARYTOOL_PROFILE       keychain profile created once with:
#                              xcrun notarytool store-credentials whittle-notary \
#                                --apple-id you@example.com --team-id TEAMID \
#                                --password "app-specific-password"
#   or all three of APPLE_ID, APPLE_TEAM_ID, APPLE_APP_SPECIFIC_PASSWORD.
#
# Optional:
#   VERSION, BUILD_NUMBER    see build.sh
#   DIST_DIR                 output folder (default: dist)
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${VERSION:-$(tr -d '[:space:]' < VERSION)}"
BUILD_NUMBER="${BUILD_NUMBER:-$(git rev-list --count HEAD)}"
DIST_DIR="${DIST_DIR:-dist}"
APP=".build/Whittle.app"
ZIP="$DIST_DIR/Whittle-$VERSION.zip"

if [ -z "${CODESIGN_IDENTITY:-}" ] || [ "$CODESIGN_IDENTITY" = "-" ]; then
    echo "CODESIGN_IDENTITY must be a Developer ID Application identity (not ad-hoc)." >&2
    exit 1
fi
if [ -z "${NOTARYTOOL_PROFILE:-}" ] && { [ -z "${APPLE_ID:-}" ] || [ -z "${APPLE_TEAM_ID:-}" ] || [ -z "${APPLE_APP_SPECIFIC_PASSWORD:-}" ]; }; then
    echo "Set NOTARYTOOL_PROFILE, or APPLE_ID + APPLE_TEAM_ID + APPLE_APP_SPECIFIC_PASSWORD." >&2
    exit 1
fi
if [ -e "$ZIP" ]; then
    echo "$ZIP already exists; bump VERSION or remove it first." >&2
    exit 1
fi

VERSION="$VERSION" BUILD_NUMBER="$BUILD_NUMBER" CODESIGN_IDENTITY="$CODESIGN_IDENTITY" ARCHS="arm64,x86_64" ./build.sh

echo "Verifying signature…"
codesign --verify --deep --strict --verbose=2 "$APP"

mkdir -p "$DIST_DIR"
ditto -c -k --keepParent "$APP" "$ZIP"

echo "Submitting for notarization (this can take a few minutes)…"
NOTARY_ARGS=(submit "$ZIP" --wait)
if [ -n "${NOTARYTOOL_PROFILE:-}" ]; then
    NOTARY_ARGS+=(--keychain-profile "$NOTARYTOOL_PROFILE")
else
    NOTARY_ARGS+=(--apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" --password "$APPLE_APP_SPECIFIC_PASSWORD")
fi
xcrun notarytool "${NOTARY_ARGS[@]}"

echo "Stapling notarization ticket…"
xcrun stapler staple "$APP"
xcrun stapler validate "$APP"
spctl --assess --type execute --verbose=2 "$APP"

rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
( cd "$DIST_DIR" && shasum -a 256 "$(basename "$ZIP")" > "$(basename "${ZIP%.zip}.sha256")" )

echo
echo "Built $ZIP"
cat "$DIST_DIR/$(basename "${ZIP%.zip}.sha256")"
echo
echo "Next: tag v$VERSION, create a GitHub release, upload the zip, then update the"
echo "Homebrew cask sha256 (packaging/homebrew/whittle.rb) and docs/RELEASING.md."
