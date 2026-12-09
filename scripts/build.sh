#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

configuration="${1:-debug}"
if [[ "$configuration" != "debug" && "$configuration" != "release" ]]; then
    echo "Usage: bash scripts/build.sh [debug|release]" >&2
    exit 1
fi

export CLANG_MODULE_CACHE_PATH="$PWD/.build/ModuleCache"
export SWIFTPM_MODULECACHE_OVERRIDE="$PWD/.build/ModuleCache"
swift build --configuration "$configuration" --disable-sandbox --cache-path "$PWD/.build/cache" --config-path "$PWD/.build/config" --security-path "$PWD/.build/security" --manifest-cache local
binary_dir="$(swift build --configuration "$configuration" --show-bin-path --disable-sandbox --cache-path "$PWD/.build/cache" --config-path "$PWD/.build/config" --security-path "$PWD/.build/security" --manifest-cache local)"
app_dir="$PWD/dist/Notch.app"
mkdir -p "$app_dir/Contents/MacOS"
xcrun swiftc -O -swift-version 6 -target "$(uname -m)-apple-macosx14.0" \
    -module-cache-path "$CLANG_MODULE_CACHE_PATH" \
    Sources/Notch/ScreenshotRouting.swift Support/ScreenshotRecoveryMain.swift \
    -o "$app_dir/Contents/MacOS/NotchScreenshotRecovery"
codesign --force --sign - "$app_dir/Contents/MacOS/NotchScreenshotRecovery"
xcrun swiftc -O -swift-version 6 -target "$(uname -m)-apple-macosx14.0" \
    -module-cache-path "$CLANG_MODULE_CACHE_PATH" \
    Sources/Notch/YouTubeProtocol.swift Support/YouTubeHostMain.swift \
    -o "$app_dir/Contents/MacOS/NotchYouTubeHost"
codesign --force --sign - "$app_dir/Contents/MacOS/NotchYouTubeHost"
mkdir -p "$app_dir/Contents/Resources/YouTubeExtension"
cp BrowserExtension/* "$app_dir/Contents/Resources/YouTubeExtension/"
bash scripts/build-media.sh "$app_dir/Contents/Frameworks/MediaRemoteAdapter.framework"
mkdir -p "$app_dir/Contents/Resources/MediaRemote"
cp Vendor/MediaRemoteAdapter/bin/mediaremote-adapter.pl "$app_dir/Contents/Resources/MediaRemote/"
cp Vendor/MediaRemoteAdapter/LICENSE "$app_dir/Contents/Resources/MediaRemote/LICENSE"
cp "$binary_dir/Notch" "$app_dir/Contents/MacOS/Notch"
cp Support/Info.plist "$app_dir/Contents/Info.plist"
bash scripts/build-icon.sh "$app_dir/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$app_dir"
echo "Built $app_dir"
