#!/bin/bash
# Builds Whittle.app via Swift Package Manager. SPM is required because the
# SwiftUI property wrappers (@State etc.) need their macro plugins, which bare
# swiftc does not load ("plugin for module 'SwiftUIMacros' not found").
set -euo pipefail
cd "$(dirname "$0")"
source ./clt-workaround.sh

EXTRA=()
for flag in "${SWIFT_EXTRA_FLAGS[@]:-}"; do
    [ -n "$flag" ] && EXTRA+=(-Xswiftc "$flag")
done

APP=".build/Whittle.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "Compiling…"
swift build -c release --product Whittle "${EXTRA[@]}"

cp ".build/release/Whittle" "$APP/Contents/MacOS/Whittle"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

echo "Signing (ad-hoc)…"
codesign --force --sign - "$APP"

echo "Built $APP"
echo "Run with: open $APP"

