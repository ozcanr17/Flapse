#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
device="${1:?Pass the UDID of the isolated Flapse QA simulator}"
shift
mkdir -p QA/test_outputs
result="QA/test_outputs/Flapse-$(date +%Y%m%d-%H%M%S).xcresult"
xcodebuild -project Flapse.xcodeproj -scheme Flapse \
  -destination "id=$device" -derivedDataPath build/DerivedData-publish-final \
  -parallel-testing-enabled NO -resultBundlePath "$result" "$@" test
xcrun xcresulttool get test-results summary --path "$result"
