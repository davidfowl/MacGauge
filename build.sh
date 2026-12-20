#!/bin/bash
set -eu
cd "$(dirname "$0")"
export CLANG_MODULE_CACHE_PATH="$PWD/.cache"
dir=MacGauge.app/Contents
mkdir -p "$dir/MacOS" "$dir/Resources"
cp Assets/MacGauge.icns "$dir/Resources/"
cp Info.plist "$dir/"
swiftc -swift-version 6 -target arm64-apple-macos14 -O Settings.swift WiFi.swift Metrics.swift Panel.swift main.swift -o "$dir/MacOS/MacGauge"
codesign --force --sign - MacGauge.app
