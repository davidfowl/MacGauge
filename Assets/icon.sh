#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
icons=../MacGauge/Assets.xcassets/AppIcon.appiconset
for n in 16 32 128 256 512; do
  rsvg-convert -w "$n" MacGauge.svg > "$icons/icon_${n}x${n}.png"
  rsvg-convert -w "$((2*n))" MacGauge.svg > "$icons/icon_${n}x${n}@2x.png"
done
cp "$icons/icon_128x128@2x.png" ../docs/icon.png
