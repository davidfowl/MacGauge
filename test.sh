#!/bin/bash
set -eu
cd "$(dirname "$0")"
if [[ ${1:-} == --screenshots ]]; then export TEST_RUNNER_MACGAUGE_SCREENSHOTS=1; shift; fi
exec xcodebuild -scheme MacGauge -destination 'platform=macOS,arch=arm64' -derivedDataPath .build test "$@"
