#!/usr/bin/env bash
# Builds PRWatcher.app without Xcode: SwiftPM produces the binary, this script wraps it in a bundle.
# The bundle is required for notifications (they need a bundle identifier) and for LSUIElement (no Dock icon).
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release
bin="$(swift build -c release --show-bin-path)/PRWatcher"

app="build/PRWatcher.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/PRWatcher"
cp Resources/Info.plist "$app/Contents/Info.plist"
# Regenerate with `swift scripts/generate-icon.swift` after changing the icon drawing.
cp Resources/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"

# Ad-hoc signature: enough to run locally. Each rebuild changes the signature,
# so macOS asks once more for Keychain access to the stored token.
codesign --force --sign - "$app"

echo "Built $PWD/$app"
