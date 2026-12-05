# Execution matrix — 2026-12-05

These statuses apply only to the described scope. Primary runtime: iPhone 14 / iOS 26.5; compatibility probes: iPhone 14 / iOS 18.4. See handoff for simulator UDIDs. Baseline is 8bab2dd plus pre-existing changes. No physical-device or production test is inferred from this matrix.

| ID | Scenario / persona | Method | Status / evidence |
|---|---|---|---|
| NAV-01 | Onboarding, skip Apple sign-in, reach creation | Native exploratory | Passed. Viewed first Home, welcome, Projects and optional sign-in. |
| NAV-02 | Rapid tab navigation, theme change, Settings welcome replay, feedback | XCTest | Passed. Baseline tests RapidTabNavigation, FullJourney and FeedbackSheet. No p95 measured. |
| PROJECT-01 | New blank project, open detail, gate second project, invite UI | XCTest | Passed. Invite opening does not verify CloudKit synchronization. |
| PROJECT-02 | Two populated projects, rename, delete/restore, upgrade | Manual | Not fully run. Installation with different signing flags is not a production upgrade. Persistent relaunch is covered separately in OUT-02. |
| PHOTO-01 | Cancel, reopen, correct selection and import three Photos samples | Native exploratory | Passed before fixes; project card showed three frames. |
| PHOTO-02 | Nine generated plant frames appear in system library and picker | Native exploratory | Passed. [Library](screenshots/baseline/photos-library-plant.png). Actual project import is a separate scenario. |
| PHOTO-03 | Import generated plant sequence newest-first and create video | UI test on populated Photos | Passed: 9 selected, 9 in project, create tapped once, output visually progresses seedling to mature plant. |
| PHOTO-04 | Offset-aware metadata with reversed local clock order | Integration | Passed, PhotoImportMetadataTests. |
| PHOTO-05 | Large/mixed orientation, duplicates, denied/limited read, interrupted import | Manual | Not Run. The 365-file loader sample below is not a full picker benchmark. |
| PHOTO-06 | Actual loader/downsample/chronology with 9, 100, 365 fixture files | Integration | Passed on simulator; one run each 0.065 s / 0.470 s / 1.450 s. Low-resolution reused tiles, no PHPicker or real-device performance claim. |
| A11Y-01 | Structural audit of Home, Projects, Settings | XCTest | Baseline Passed; broad regression timed out without a specific violation; dedicated retest Passed. |
| A11Y-02 | Largest text essentials and light/dark samples | XCTest and visual | Existing suite Passed. Full VoiceOver, Reduce Motion, RTL and long-localization layouts not verified. |
| CAM-01 | Camera screen/shutter or explicit hardware failure feedback | XCTest | First install failed; camera scenario subsequently passed on regression. Physical capture unverified. |
| RENDER-01 | Media duration, resolution, thumbnail, automatic beats/manual time | XCTest | Suite coverage. Fade test Passed using decoded samples. |
| BG-01 | Lock/unlock long render, cancel indicator, force close | Physical | Blocked by physical-device requirement. |
| OUT-01 | Save/play video, Files/Photos/share and inspect file | Integration / native | Studio file write covered in suite. Manual OS sharing still separate. |
| OUT-02 | Wide room project → one-tap export → Save → terminate/relaunch → verify Projects and Saved | XCTest, persistent isolated store | Passed on iOS 26.5. [Saved after relaunch](evidence/saved-after-relaunch.png); store verified one additional video row. |
| ARCH-01 | Project archive and folder round-trip metadata | XCTest | Covered by ProjectArchiveTests. Files and cross-device transfer remain separate. |
| STORE-01–07 | IAP, offer and entitlement | StoreKit/fake/owner | See [commercial matrix](SUBSCRIPTION_TEST_MATRIX.md). |
| PRIV-01 | Face ID, hidden and notification/widget isolation | Physical | Not Run; static audit found and mitigated stale-publish risks. |
| PRIV-02 | Saved-movie metadata save fails during permanent deletion | XCTest, read-only SQLite store | Passed. Existing original bytes preserved when metadata could not be saved. |
| CLOUD-01 | Two-account CK invite/sync/upgrade | Owner Sandbox/TestFlight | Blocked; 3 entitlement-dependent cases excluded from broad simulator run. |
| COMPAT-01 | Saved empty state, full journey, import panel and fast repeated tabs | XCTest | 4/4 passed on iPhone 14/iOS 18.4. This is smoke coverage, not full compatibility. |
| RELEASE-01 | Unsigned arm64 Release archive, structural preflight | xcodebuild + preflight | Passed for the working-tree candidate. Both privacy manifests present; QA/StoreKit fixtures and Debug strings absent. |
| RELEASE-02 | Distribution-signed validation and TestFlight | Owner | Blocked; no distribution identity installed or external validation performed. |
| N/A-01 | Standalone Flapse backend and RevenueCat SDK | Scope | Not Applicable; not in this build. |
