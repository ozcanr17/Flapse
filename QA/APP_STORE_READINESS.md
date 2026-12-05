# Submission checks — inspected 2026-12-05

Reviewed [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) sections 2.1 (complete app, valid links and on-device verification), 3.1.2 (ongoing subscription value and clear terms), and 5.1.1 (privacy policy and data handling), plus [submission guidance](https://developer.apple.com/app-store/submitting/), [privacy manifests](https://developer.apple.com/documentation/bundleresources/privacy-manifest-files) and [subscription guidance](https://developer.apple.com/app-store/subscriptions/).

Xcode 26.6 / iOS SDK 26.5, minimum iOS 17, bundle ID rozcan.Flapse, version 1.0 (1). Release preflight passed: plist/entitlement/manifest structure, required permissions, no ATT/IDFA references in the scanned source, three matching local product IDs, restore entry point, screenshot sizes and alpha, 1024px icon, live privacy/support URLs. This is a structural check; confirm App Privacy disclosures, music rights, sandbox-to-production IAP parity and actual signed build in App Store Connect.

1. Resolve open P1 findings in the [register](DEFECT_REGISTER.md), including hidden-item surfaces and saved-video failure cases.
2. Complete the [iPhone and TestFlight plan](REAL_DEVICE_TEST_PLAN.md).
3. Check App Store Connect paid agreement/bank/tax, all three SKUs and actual trials, age rating and export compliance. Local StoreKit is not an App Store Connect test.
4. Deploy and verify CloudKit schema with two separate Apple test accounts. Match actual feedback email/user content/diagnostics to App Privacy and the policy. Confirm music clearance and review notes. Keep Sign in with Apple optional for non-account features.
5. Make an archive from the exact signed candidate, then Validate App in Organizer. No upload or publication in this session.

Marketing order: populated project/result → import or capture → timeline → studio/audio → saved/share. Keep internal generated fixtures out of public materials unless cleared, and do not imply real customer testimony.
