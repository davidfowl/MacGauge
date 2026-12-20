#!/bin/bash
set -eu
cd "$(dirname "$0")"
xcodebuild -scheme MacGauge -configuration Release -destination "generic/platform=macOS" -derivedDataPath .build build "$@"
ditto .build/Build/Products/Release/MacGauge.app MacGauge.app
