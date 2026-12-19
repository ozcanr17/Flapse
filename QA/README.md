# Flapse release qualification

Current follow-up: [Studio UI and interaction qualification, 2026-12-06](reports/STUDIO_UI_QUALIFICATION_20261206.md).
See [TestFlight exit criteria](TESTFLIGHT_TEST_PLAN.md) before any external release verification.

Start with [Handoff](HANDOFF.md), [scope and procedures](MASTER_QA_PLAN.md), [feature inventory](FEATURE_INVENTORY.md), [screen inventory](SCREEN_INVENTORY.md), [test matrix](TEST_MATRIX.md), and [defects](DEFECT_REGISTER.md). The existing [release guide](../YAYINLAMA_REHBERI.md) remains the App Store Connect operating checklist; the [release report](reports/FINAL_RELEASE_REPORT.md) records the current decision.

Latest targeted extension: [category alignment, imported audio, QR, appearance and long-render qualification](reports/MEDIA_QUALIFICATION_20261206.md).

Run on a disposable iPhone 14, never a personal simulator with private media:

```sh
xcrun simctl list runtimes
xcrun simctl create 'Flapse QA iPhone 14' com.apple.CoreSimulator.SimDeviceType.iPhone-14 com.apple.CoreSimulator.SimRuntime.iOS-26-5
xcrun simctl boot <qa-udid>
bash QA/scripts/run-simulator.sh <qa-udid> -only-testing:FlapseUITests
xcrun simctl io <qa-udid> screenshot QA/screenshots/after/example.png
```

Use the dataset manifest and preparation script before running Photos E2E. The ordinary app launch uses persistent storage; the existing `--uitests` mode uses an in-memory store, so persistence must also be checked without that argument. Run one test host at a time. Release and physical-device gates are separate from Debug tests. Do not put private photos, receipts, signing identities or unredacted logs into the report.

### Opt-in qualification

- Generated series: inspect the populated picker first. On a fresh iPhone 14 in Turkish, use `TEST_RUNNER_FLAPSE_QA_PLANT_PICKER=1` and test `FlapseUITests/PopulatedProjectQualificationTests/testGeneratedPlantSequenceThroughSystemPicker`. For the landscape room variant on an empty persistent store, add `TEST_RUNNER_FLAPSE_QA_PERSIST=1`; the saved title will be QA Room. Once imported, retest with `TEST_RUNNER_FLAPSE_QA_PERSISTED_PROJECT='QA Room'` and test `testImportedLandscapeProjectFitsScreenAndExports`.
- Sign-in: set `TEST_RUNNER_FLAPSE_QA_FRESH_GATE=1` only on an isolated app install that has not skipped sign-in before. Run `testSignInExplanationFitsAndSkipOpensImporter`.
- Stress: after installation use `xcrun simctl get_app_container <udid> rozcan.Flapse data` to find the disposable app sandbox, then copy the 365 generated JPEGs into its `tmp/qa-stress` directory. Run `FlapseTests/PhotoImportMetadataTests/testPreparedPhotoImportStress` with `TEST_RUNNER_FLAPSE_QA_STRESS=1`. This runs actual loading, decoding and sort, but not Photos UI or a realistic high-resolution memory benchmark.
- Output validation: `bash QA/scripts/inspect-video.sh <file.mp4>` checks reported dimensions/codec/duration and decodes the full output using ffmpeg. Inspect representative frames separately.
- StoreKit: see the [subscription matrix](SUBSCRIPTION_TEST_MATRIX.md). Do not count a skipped, mocked or unavailable environment as a purchase pass.
