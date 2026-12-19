# Handoff — 2026-12-05 release qualification

**2026-12-19 release fixes:** start with [current readiness](APP_STORE_READINESS.md), not the August signed build. The quiet render default, Home project lock and iCloud backup copy passed focused simulator tests. The newest arm64 archive is unsigned. Verify the policy served by GitHub Pages with `bash scripts/release_preflight.sh --require-live-policy`; use the current source for signing, store assets, CloudKit Production and physical TestFlight before submission. Local evidence is under `QA/test_outputs/release-check-20261219/`. No App Store upload.

**Approved theme presets:** [six palettes, verification, and screenshots](reports/THEME_PALETTE_PREVIEW_20261207.md). The six presets now ship by default in Debug and Release, stored IDs and custom colors are preserved, and names are available in all app languages. `--palette-preview` is no longer used. Use `ThemePresets.swift` as the source of truth for preset colors; do not add a second palette table for Settings or the export outro.

**Liquid Glass:** [default rollout](reports/LIQUID_GLASS_DEFAULT_20261207.md) enables the approved tab lens, shared surfaces and segmented controls in ordinary iOS 26 Debug and Release builds. The preview flag is obsolete. Keep native lenses in a decorative background and keep the pre-iOS 26, Reduce Transparency and large-text fallbacks. Test unsigned Settings via the existing in-memory route so CKContainer does not initialize without its entitlement.

**2026-12-07 expanded stress coverage:** [12 stills per category and 12 Video clips](reports/ALIGNMENT_STRESS_20261207.md) with camera/lighting perturbations, split macOS Vision and iOS rendering, and a native scene path. Do not call three base angles 12 independent views. Keep the crop budget and full-set structural confirmation when joining scene segments; keep the animal majority gate and do not infer a distant child's identity from a single classification. Four distant child shots, more extreme dog poses and partial paper perspective remain open.

**2026-12-07 render status and mixed-family targeting:** [new evidence](reports/FAMILY_ALIGNMENT_AND_RENDER_STATUS_20261207.md) supersedes the old assumption that the square box was app chrome. Do not submit `BGContinuedProcessingTask` at Create while the Studio is already showing progress; hand off only on the foreground exit boundary, and publish terminal copy before its checkmark. New face tracking must abstain on competing identities; do not put the largest-face or scene fallback back into Baby/Child exports. This pass intentionally does not use a physical device.

**2026-12-07 independent multi-view:** [15 independent three-angle series for 13 photo categories](reports/INDEPENDENT_MULTIVIEW_20261207.md), plus Video clip-order verification, passed on a physical iPhone 17 Pro Max using the isolated **Flapse Alignment QA** app with the real renderers. The production app was not touched. The simulator's unavailable semantic models are not counted as native evidence. The user's private cat project and normal release/TestFlight gates remain separate.

**2026-12-06 latest subject alignment:** see [subject alignment and shareable framing](reports/SUBJECT_ALIGNMENT_20261206.md). Cat nose anchors use one anatomical point; the iOS MP4 from independently measured macOS landmarks passed. Do not confuse the split test with a native iPhone pass. Hardware retest and the user's original project remain the next evidence.

**Detection-gap follow-up:** [local landmark tracking](reports/SUBJECT_ALIGNMENT_20261206.md#follow-up-isolated-detection-gap) reduced the isolated crop jump in a decoded MP4 (11.64% → 0.40%) and declined ambiguous duplicate targets. Do not chain inferred landmarks or revamp tracking on the basis of simulator-only tests.

**2026-12-06 mission follow-up:** see [mission gap review](reports/MISSION_GAP_REVIEW_20261206.md) first for the latest integrity, commercial, hard alignment and unsigned Release results. The generated multi-angle cat test is not qualified on iPhone; the simulator cannot initialize its animal models. Do not report improved cat alignment from the broader scene matcher.

**Export follow-up:** the photo and video composers share the export-label layout and a 2-second outro. Snapshot localized outro copy before background rendering. Studio must still show a copyable local caption when the on-device model is unavailable or fails; do not hide the action based solely on model readiness.

**2026-12-06 studio follow-up:** [studio UI qualification](reports/STUDIO_UI_QUALIFICATION_20261206.md) covers the reported status-area overlap and subsequent style revisions. Keep the shared green-and-white aperture facing the same direction as AppIcon in both Studio states. Use the shared filled-control colors: white text on colored fills, dark ink only on near-white fills. The previously archived thumbnail revision is not the signed candidate.

**2026-12-06 follow-up:** [media qualification](reports/MEDIA_QUALIFICATION_20261206.md) records measured alignment on deliberately transformed photographs for all photo categories, imported-file rhythm measurements, QR decoding, appearance review and the 365-frame background/reopen/cancel run. This does not clear the original hardware or commercial gates.

**NO-GO.** Do not submit. This pass found and corrected concrete defects, but commercial, privacy and device gates are open. Branch: main. Starting commit: 8bab2dd, with an extensive pre-existing dirty worktree. Preserve all existing work. No remote push, App Store upload, financial transaction or production configuration change.

Devices created for this task: automated iPhone 14 (iOS 26.5, `8E41FFB0-CF3B-48A8-B97B-56E09D1043FE`), exploratory iPhone 14 (iOS 26.5, `30E33227-7C18-45A3-B5A9-E847CC13B2EE`), compatibility iPhone 14 (iOS 18.4, `F94B42F8-7AC5-4491-8EFD-DB2019F63E9B`). Xcode 26.6. Use one Xcode test run at a time and no user photos.

Primary evidence: `build/QA-baseline-20261205.xcresult`; `QA/test_outputs/` bundles for regression, focused, gate/integrity, persistence-final and iOS 18 compatibility; selected screenshots in `QA/evidence/`; generated assets under `QA/test_assets/generated/`. The final unsigned working-tree archive is `build/Flapse-QA-qualified-20261205.xcarchive`. Large generated artifacts are intentionally not in Git. See [report](reports/FINAL_RELEASE_REPORT.md) and [matrix](TEST_MATRIX.md).

Changes: bound detail hero geometry, readable and scrollable sign-in sheet, accurate empty-photo copy, offset-aware Photos import dates, incremental downsampling, purchase restore feedback, generic OS-facing render task title, audio-only mix before passthrough, stable studio state and reusable QA tests. OS-dependent iPhone 14 cancellation indicator is still a physical-device gate. Qualification used the working tree, which still contains pre-existing local changes; the QA commits by themselves are not the exact archived source.

Next:

1. Verify mitigated QA-08/09 under real device memory pressure and with hide/delete widget and reminder races. The read-only database regression for QA-08 passed. Do not unlink media before the metadata save or allow an older async snapshot to publish over a newer one.
2. Local StoreKit trial and expiry passed on iOS 18.4. Re-test on a working current iOS runtime and Sandbox TestFlight; the CLI iOS 26.5 product-load failure is not a production result. Do not present Debug fallback prices as production evidence.
3. Extend iOS 18.4 smoke coverage to the rest of the workflows; test iOS 17, iPad, RTL, largest text by sheet and physical background/cancel. Execute all remaining scenarios in [matrix](TEST_MATRIX.md), [release gates](APP_STORE_READINESS.md), and a genuinely independent simulator run.
4. Owner must verify actual products/trials, CloudKit Production and 2-account sync, disclosures/music rights, signing + Validate and physical TestFlight before submission. Existing August release evidence does not validate current code.

Before requesting another media set, try staged files under /tmp via the provided loader. Direct workspace paths failed with Photos error 3302. Simulator cursor hit-testing was intermittently unavailable over the picker; XCUITest with observed iPhone 14 geometry succeeded. Keep that coordinate test opt-in and only for its documented seeded library.
