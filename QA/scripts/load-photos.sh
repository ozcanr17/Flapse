#!/usr/bin/env bash
set -euo pipefail
device="${1:?Pass the UDID of the isolated Flapse QA simulator}"
shift
(( $# > 0 )) || exit 64
staging="$(mktemp -d /tmp/flapse-qa-media.XXXXXX)"
cp "$@" "$staging/"
xcrun simctl addmedia "$device" "$staging"/*
printf 'Staged fixtures: %s\n' "$staging"
