#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export CLANG_MODULE_CACHE_PATH="$PWD/.cache"
mkdir -p .cache
swiftc -swift-version 6 Metrics.swift Tests/MemoryTests.swift -o .cache/memoryTests
.cache/memoryTests
swiftc -swift-version 6 WiFi.swift Tests/WiFiTests.swift -o .cache/wifiTests
.cache/wifiTests
swiftc -swift-version 6 Metrics.swift WiFi.swift Settings.swift Panel.swift Tests/PanelTests.swift -o .cache/panelTests
.cache/panelTests "$@"
