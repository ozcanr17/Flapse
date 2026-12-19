#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/../.."
profile=${1:?Pass an existing wildcard iOS Development provisioning profile}
identity=${2:?Pass the matching local Apple Development signing identity}
fixtures=${3:-QA/test_assets/generated/multiview-20261207}
application=$(security cms -D -i "$profile" | plutil -extract Entitlements.application-identifier raw -)
case "$application" in
  *'.*') team=${application%.*} ;;
  *) echo "A local wildcard profile is required for the separate QA app." >&2; exit 1 ;;
esac
mkdir -p build
out=$(mktemp -d "$(pwd)/build/physical-alignment.XXXXXX")
bundle="$out/FlapseAlignmentQA.app"
mkdir "$bundle"
cp QA/physical-probe/Info.plist "$bundle/Info.plist"
cp "$profile" "$bundle/embedded.mobileprovision"
cp QA/test_assets/multiview-manifest.json "$bundle/manifest.json"
for board in portraits family body scenes pets; do cp "$fixtures/$board.png" "$bundle/$board.png"; done
signing="$out/entitlements.plist"
plutil -create xml1 "$signing"
plutil -insert application-identifier -string "$team.rozcan.FlapseAlignmentQA" "$signing"
plutil -insert 'com\.apple\.developer\.team-identifier' -string "$team" "$signing"
plutil -insert get-task-allow -bool YES "$signing"
sdk=$(xcrun --sdk iphoneos --show-sdk-path)
xcrun --sdk iphoneos swiftc -parse-as-library -swift-version 5 -O \
  -target arm64-apple-ios17.0 -sdk "$sdk" \
  QA/physical-probe/ProbeApp.swift QA/physical-probe/ProbeSupport.swift \
  Flapse/{ImageDownsampler,LogoMark,LegalLinks}.swift \
  Flapse/Features/Export/{FrameAligner,PetFaceLandmarks,PlanarSubjectRegistration,SceneSimilarityMatcher,StructuralAlignment,FlowMorpher,TimelapseComposer,TimelapseAudio,VideoClipComposer}.swift \
  -o "$bundle/FlapseAlignmentQA"
codesign --force --sign "$identity" --entitlements "$signing" --generate-entitlement-der "$bundle"
codesign --verify --strict "$bundle"
printf '%s\n' "$bundle"
