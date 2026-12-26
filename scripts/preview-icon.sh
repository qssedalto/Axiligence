#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tool="${ICTOOL:-/Volumes/Macintosh SSD/Applications/Icon Composer.app/Contents/Executables/ictool}"
if [[ ! -x "$tool" ]]; then tool="/Applications/Icon Composer.app/Contents/Executables/ictool"; fi
mkdir -p dist/Appearances
for mode in Default Light Dark ClearLight ClearDark TintedLight TintedDark; do
  "$tool" "$PWD/Branding/AppIcon.icon" --export-image --platform macOS --rendition "$mode" \
    --width 512 --height 512 --scale 1 --output-file "$PWD/dist/Appearances/$mode.png"
done
