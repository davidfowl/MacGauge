#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p ../.cache/MacGauge.iconset
for n in 16 32 128 256 512; do
  rsvg-convert -w "$n" MacGauge.svg > "../.cache/MacGauge.iconset/icon_${n}x${n}.png"
  rsvg-convert -w "$((2*n))" MacGauge.svg > "../.cache/MacGauge.iconset/icon_${n}x${n}@2x.png"
done
iconutil -c icns ../.cache/MacGauge.iconset -o MacGauge.icns
cp ../.cache/MacGauge.iconset/icon_128x128@2x.png ../docs/icon.png
