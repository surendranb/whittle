#!/bin/bash
# Builds Whittle.app via Swift Package Manager. SPM is required because the
# SwiftUI property wrappers (@State etc.) need their macro plugins, which bare
# swiftc does not load ("plugin for module 'SwiftUIMacros' not found").
#
# Environment:
#   ARCHS=arm64,x86_64      architectures to build (default: both, universal)
#   VERSION=x.y.z           overrides the VERSION file
#   BUILD_NUMBER=n          overrides the monotonic bundle build number
#   CODESIGN_IDENTITY="-"   ad-hoc by default; a "Developer ID Application: …"
#                           identity enables hardened runtime + secure timestamp
set -euo pipefail
cd "$(dirname "$0")"
source ./clt-workaround.sh

VERSION="${VERSION:-$(tr -d '[:space:]' < VERSION)}"
BUILD_NUMBER="${BUILD_NUMBER:-$(git rev-list --count HEAD 2>/dev/null || echo 1)}"
ARCHS="${ARCHS:-arm64,x86_64}"
CODESIGN_IDENTITY="${CODESIGN_IDENTITY:--}"

EXTRA=()
for flag in ${SWIFT_EXTRA_FLAGS[@]+"${SWIFT_EXTRA_FLAGS[@]}"}; do
    [ -n "$flag" ] && EXTRA+=(-Xswiftc "$flag")
done

APP=".build/Whittle.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "Compiling ${VERSION} (${BUILD_NUMBER}) for ${ARCHS}…"
SLICES=()
for arch in ${ARCHS//,/ }; do
    case "$arch" in
        arm64) triple="arm64-apple-macos14.0" ;;
        x86_64) triple="x86_64-apple-macos14.0" ;;
        *) echo "Unsupported arch: $arch" >&2; exit 1 ;;
    esac
    swift build -c release --product Whittle \
        --triple "$triple" --scratch-path ".build/arch-$arch" ${EXTRA[@]+"${EXTRA[@]}"}
    SLICES+=(".build/arch-$arch/release/Whittle")
done

if [ "${#SLICES[@]}" -eq 1 ]; then
    cp "${SLICES[0]}" "$APP/Contents/MacOS/Whittle"
else
    lipo -create -output "$APP/Contents/MacOS/Whittle" "${SLICES[@]}"
fi

cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD_NUMBER" "$APP/Contents/Info.plist"

if [ "$CODESIGN_IDENTITY" = "-" ]; then
    echo "Signing (ad-hoc)…"
    codesign --force --sign - "$APP"
else
    echo "Signing with hardened runtime as $CODESIGN_IDENTITY…"
    codesign --force --options runtime --timestamp --sign "$CODESIGN_IDENTITY" "$APP"
fi

echo "Built $APP ($(lipo -archs "$APP/Contents/MacOS/Whittle"))"
echo "Run with: open $APP"
