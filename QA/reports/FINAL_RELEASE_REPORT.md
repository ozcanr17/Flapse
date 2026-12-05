# Flapse release qualification — 2026-12-05

**NO-GO for public release.** Flapse built successfully and the primary Photos → project → render → Save → relaunch path passed on the iPhone 14 simulator. iOS 26.5 StoreKit testing did not return products; App Store Connect/Sandbox, physical-device, distribution signing, CloudKit and TestFlight gates remain unverified. This is a dated qualification record, not proof that every UI control or localization passed.

## Executed evidence

- Three isolated iPhone 14 simulators, two on iOS 26.5 and one on iOS 18.4, Xcode 26.6. See [handoff](../HANDOFF.md) for IDs. Baseline was `8bab2dd` plus already-present local modifications. Native exploratory interaction included initial Home/welcome, Projects, optional sign-in/skip, cancel and reopen of Apple's picker, correction of a selection, and three-photo one-tap import. The iOS Photos app and PHPicker visibly showed all nine generated plant assets. No private photos were used.
- **Baseline XCTest:** xcresult summary 9 passed, 1 failed (simulator app-install promise); the launch test also produced 40 locale/appearance attachments which are executions/configurations of one test identifier, not 40 different user journeys. Visually inspected welcome, Home, Projects, populated detail, import panel, paywall, Settings and Saved samples. Did not inspect every captured launch variant.
- **Broad regression:** 221/223 passed, two failed: StoreKit local product load and XCTest accessibility timeout. Camera test passed on retest. Three CloudKit-entitlement-dependent tests were explicitly excluded, not counted as passes.
- **Focused:** 3/4 passed. System Photos → nine plant photos selected newest-first → project count 9 → one tap render; accessibility audit passed on isolated retry; audio fade PCM test passed. StoreKit still returned no products, with SKInternalErrorDomain Code 3. No simulated or real purchase was completed.
- **Sign-in and integrity retest:** 2/2 passed. A full sign-in explanation and Skip → importer were verified; simulated read-only SwiftData save failure preserved original stored-video bytes. [Before and after evidence](../evidence/README.md).
- **Persistent room project retest:** 1/1 passed. Nine 16:9 inputs imported in an earlier run; tested detail bounds, one-tap render, save confirmation, terminate/relaunch, then Projects and Saved. The isolated store has the one room project and four saved rows, up from three after a single new save; the four thumbnails in [Saved after relaunch](../evidence/saved-after-relaunch.png) were visually inspected. The room shots are synthetic fixtures.
- **iOS 18.4 compatibility:** 4/4 passed across two bundles: Saved empty state, core journey, import panel, rapid tabs. No claim about iOS 17, background execution, or all pre-26 feature paths.
- **Local trial and expiry on iOS 18.4:** 1/1 passed with `.xcode` environment and an actual simulated `.freeTrial` offer, verified Pro in a new service instance and expiry removal. Before the harness change the products loaded but the current entitlement check failed; the final test asserts the transaction environment and uses the async StoreKit 2 API plus a bounded wait. Re-running that exact test on iOS 26.5 reproduced the empty product list (0/1). Nothing was purchased in production. See [commercial matrix](../SUBSCRIPTION_TEST_MATRIX.md).
- **Actual media:** ffprobe and complete ffmpeg decode of the Photos-generated plant output: H.264, 720×960, 30 fps, 162 frames, 5.4 s, 2,081,618 bytes. Inspected samples progress from sprout to mature foliage and end with the free-tier outro. [Local output](../test_outputs/plant-output.mp4), [sampled frames](../test_outputs/plant-output-sampled.png). The synthetic tone regression separately verifies actual fade amplitudes in output audio, not just mix properties.
- **Performance sample:** 9 / 100 / 365 prepared low-resolution JPEGs took 0.065 / 0.470 / 1.450 s, one run each, importer decode and order only on simulator. No claim about real-device memory or p95 versus baseline. High-resolution galleries and Instruments remain open.
- **Release:** successful unsigned generic arm64 archive at `build/Flapse-QA-qualified-20261205.xcarchive`, Xcode 26.6, Flapse 1.0 (1), minimum iOS 17. Preflight passed; inspected app and widget privacy manifests and absence of QA fixture/StoreKit test files and Debug test/Pro strings. This Mac has an Apple Development identity and no verified Apple Distribution identity for this candidate. No signed Organizer validation, upload, pricing change, real payment or production data change.

Counts report each named run independently because retests overlap; do not sum them as unique tests. Known external blockers and not-run journeys appear separately in the [test matrix](../TEST_MATRIX.md); three excluded CloudKit tests were not passes and the reported Not Applicable scope is standalone backend/RevenueCat SDK. The broad suite was mid-pass; focused retests and the archive cover the final changes.

## Changes and current limits

- Project detail allows wide photo covers and timeline previews to fill their own bounds; the initial visual fix was not sufficient to prove accessibility frames correct. Room screenshots confirmed content now fits; focus-frame and physical VoiceOver checks remain separate.
- Sign-in explanation can wrap and scroll. Empty project instructions now reflect actual camera/Photos actions. No global redesign or paid entitlement override added.
- Preserve EXIF timezone without requiring broad Photos permission; downsample while loading instead of retaining a batch of originals. No change to original content in Photos.
- Restore shows errors separately from missing entitlements. Generic system render title avoids displaying private project titles. Fade is mixed as AAC before passthrough, preserving compressed video.
- Guard widget snapshot supersession, serialize replacement reminder requests, protect in-flight video copies from orphan removal, and save metadata before permanent file deletion. These changes need physical widget/notification verification and write-failure injection; they are not full privacy certification.
- Retain the studio model when the saved job is removed from the active list; stop exposing the underlying tabs to accessibility while the launch overlay is up. No visual navigation or animation redesign.

### Local commits and candidate boundary

`17434d9` (Photos dates and memory), `b75c829` (restore), `112bcdb` (sign-in/project layout), `605bbb7` (saved media and secondary surfaces), `53631a3` (audio fades), `b323796` (studio state and splash accessibility), followed by the QA documentation/test commit. The exact working-tree build includes pre-existing local changes that were not staged into these commits. The generic OS title currently remains in that mixed render-service diff. No push.

Key source files: `PhotoLibraryImporter.swift`, `SignInGateSheet.swift`, `ProjectDetailView.swift`, `StoreService.swift`, `PaywallViewModel.swift`, `SettingsView.swift`, `RecentlyDeletedView.swift`, `TimelapseRenderService.swift`, `WidgetStateWriter.swift`, `ReminderScheduler.swift`, `TimelapseAudio.swift`, `TimelapseExportSheet.swift`, and `ContentView.swift`. Tests include `PhotoImportMetadataTests`, `PaywallViewModelTests`, `SavedTimelapseIntegrityTests`, decoded PCM/composer regression, `PopulatedProjectQualificationTests`, and `StoreKitQualificationTests` (opt-in).

## Evidence index and rerun

- [QA index](../README.md), [scope/personas](../MASTER_QA_PLAN.md), [feature inventory](../FEATURE_INVENTORY.md), [screen inventory](../SCREEN_INVENTORY.md), [test matrix](../TEST_MATRIX.md), [defect register](../DEFECT_REGISTER.md).
- [Generated data provenance](../TEST_DATA_PLAN.md) and [asset manifest](../test_assets/manifest.json). Nine plant, nine room plus landscape variants; 365-file synthetic repetitions for stress only. Remaining realistic persona datasets not produced.
- [Independent audit](../INDEPENDENT_AUDIT.md): independent source and macOS AVFoundation probe done; independent iPhone simulator end-to-end still pending. No equivalence implied.
- [StoreKit matrix](../SUBSCRIPTION_TEST_MATRIX.md), [Apple requirements and release gates](../APP_STORE_READINESS.md), [physical device/TestFlight scripts](../REAL_DEVICE_TEST_PLAN.md).

## Owner actions before submission

1. In App Store Connect confirm active Paid Apps agreement, banking and tax, each SKU and introductory offer. Run trial/cancel/renew/expiry/restore/refund with Sandbox only.
2. Deploy CloudKit Production schema, test invitations and project isolation with two users, verify App Privacy for actual feedback fields, legal links and soundtrack licensing.
3. Build from the exact review candidate and run signed Validate in Organizer. On physical iPhone 14 verify background/lock/cancel, Face ID/passcode, notifications/widgets after hiding, camera/orientation and large/high-resolution projects. Test same signed candidate via internal TestFlight before requesting review.

No review submission is authorized by this report.
