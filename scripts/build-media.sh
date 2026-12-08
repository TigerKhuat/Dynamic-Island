#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

output="${1:-$PWD/.build/media/MediaRemoteAdapter.framework}"
source_root="$PWD/Vendor/MediaRemoteAdapter"
version_dir="$output/Versions/A"
mkdir -p "$version_dir/Resources" "$version_dir/Headers"

sources=("$source_root"/src/adapter/*.m "$source_root"/src/private/*.m "$source_root"/src/utility/*.m)
xcrun clang -dynamiclib -fobjc-arc -fvisibility=default -O2 \
    -mmacosx-version-min=14.0 \
    -isysroot "$(xcrun --sdk macosx --show-sdk-path)" \
    -I"$source_root/include" -I"$source_root/src" \
    -framework Foundation -framework AppKit -framework UniformTypeIdentifiers \
    -install_name '@rpath/MediaRemoteAdapter.framework/Versions/A/MediaRemoteAdapter' \
    "${sources[@]}" -o "$version_dir/MediaRemoteAdapter"
cp Support/MediaRemoteAdapter-Info.plist "$version_dir/Resources/Info.plist"
cp "$source_root/LICENSE" "$version_dir/Resources/LICENSE"
cp "$source_root/include/MediaRemoteAdapter.h" "$version_dir/Headers/"
ln -sfn A "$output/Versions/Current"
ln -sfn Versions/Current/MediaRemoteAdapter "$output/MediaRemoteAdapter"
ln -sfn Versions/Current/Resources "$output/Resources"
ln -sfn Versions/Current/Headers "$output/Headers"
codesign --force --sign - "$output"
