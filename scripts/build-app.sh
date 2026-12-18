#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

swift build --configuration release --product MouseControl
bin_dir="$(swift build --configuration release --show-bin-path)"
app="$PWD/.build/Mouse Control.app"
contents="$app/Contents"
icons="$PWD/.build/AppIcon.iconset"
mkdir -p "$contents/MacOS" "$contents/Resources" "$icons"
swift scripts/icon.swift "$icons"
iconutil --convert icns --output "$contents/Resources/AppIcon.icns" "$icons"
cp App/Info.plist "$contents/Info.plist"
cp "$bin_dir/MouseControl" "$contents/MacOS/MouseControl"
plutil -lint "$contents/Info.plist"
codesign --force --sign "${SIGN_IDENTITY:--}" --entitlements App/MouseControl.entitlements --timestamp=none "$app"
codesign --verify --strict "$app"

if [[ "${1:-}" == "--install" ]]; then
    target="$HOME/Applications/Mouse Control.app"
    if [[ -e "$target" || -L "$target" ]]; then
        bundle_id="$(plutil -extract CFBundleIdentifier raw "$target/Contents/Info.plist" 2>/dev/null || true)"
        if [[ -L "$target" || "$bundle_id" != "nl.jgordijn.MouseControl" ]]; then
            echo "Kan een andere app op $target niet vervangen." >&2
            exit 1
        fi
    fi
    mkdir -p "$HOME/Applications"
    ditto "$app" "$target"
    codesign --verify --strict "$target"
    app="$target"
fi
echo "$app"
