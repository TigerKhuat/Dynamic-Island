#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

output="${1:-$PWD/.build/AppIcon.icns}"
source_image="$PWD/Assets/AppIcon/notch-logo.png"
iconset="$PWD/.build/Notch.iconset"
mkdir -p "$iconset" "$(dirname "$output")"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$source_image" --out "$iconset/icon_${size}x${size}.png" >/dev/null
    retina_size=$((size * 2))
    sips -z "$retina_size" "$retina_size" "$source_image" --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$iconset" -o "$output"
