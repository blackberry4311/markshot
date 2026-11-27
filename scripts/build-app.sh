#!/bin/bash
# Build MarkShot.app into build/. Pass --install to also copy it to /Applications.
set -euo pipefail

cd "$(dirname "$0")/.."

swift build -c release
BIN_DIR="$(swift build -c release --show-bin-path)"

APP="build/MarkShot.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/MarkShot" "$APP/Contents/MacOS/MarkShot"
cp Resources/Info.plist "$APP/Contents/Info.plist"

ID="$(security find-identity -v -p codesigning | grep "Apple Development" | head -n1 | awk '{print $2}' || true)"
if [ -z "$ID" ]; then
    echo "warning: no Apple Development identity found; signing ad-hoc (permissions may reset on rebuild)" >&2
    ID="-"
fi
codesign --force --sign "$ID" "$APP"

if [ "${1:-}" = "--install" ]; then
    rm -rf /Applications/MarkShot.app
    cp -R "$APP" /Applications/MarkShot.app
    echo "Installed /Applications/MarkShot.app"
fi

echo "Built $APP"
