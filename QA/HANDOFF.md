# Handoff — 2026-12-05 release qualification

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
