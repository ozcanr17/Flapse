# Commercial qualification

Local fixture only: monthly $0.49, yearly $4.99, lifetime $9.99; the two subscriptions are configured with one introductory week. These are not observed production prices or eligibility. Lifetime is non-consumable; Family Sharing is off in the fixture. Actual production terms and availability belong to App Store Connect.

**2026-12-19 retest, iOS 18.4:** both local StoreKit tests passed (trial → expiry and lifetime → refund) without a Pro override. [Current test bundle](test_outputs/release-check-20261219/storekit-ios18.xcresult). Production/TestFlight and current iOS purchase-host follow-up remain separate.

| ID | Applicable scenarios | Status / evidence |
|---|---|---|
| STORE-01 | Fixture product IDs and intro period; Debug paywall appearance | Static match for 3 IDs, paywall screenshot inspected. Debug fallback price is not StoreKit evidence. |
| STORE-02 | Fresh → monthly trial → entitlement recognized on service recreation → expiry | **Passed in Xcode on iOS 18.4** (`QA-ios18-trial-final-20261205.xcresult`): three products, eligible monthly trial, `.xcode` transaction with `.freeTrial`, verified Pro, consumed eligibility, fresh service still Pro, and expiry removes Pro. On iOS 26.5 the CLI run emitted SKInternalErrorDomain 3/empty products; the final retest still failed at loading (`QA-ios26-trial-final-20261205.xcresult`). No real charge or App Store Connect Sandbox trial. |
| STORE-03 | Retry/restore error vs nothing to restore; guard simultaneous taps | Fake-store regression for the sync error; physical restore not run. |
| STORE-04 | Yearly and lifetime purchase, trial ineligible, cancel, pending, interrupted purchase, plans | Local iOS 18.4 lifetime purchase passed; pending feedback passed with a fake store. Local StoreKit supplies the offer duration and billing period. Not run in Sandbox. |
| STORE-05 | Renewal, paid conversion, billing retry/grace, cancellation, expiry, revocation and refund | Local iOS 18.4 trial expiry and lifetime refund removed entitlement (`QA-gap-storekit-18-20261206.xcresult`, 2/2). Not run in Sandbox. Confirm photos and exports are not deleted when access changes. |
| STORE-06 | Restore after reinstall, offline access, delayed entitlement, purchase on another device | Not run in Sandbox/TestFlight. |
| STORE-07 | Family Sharing | N/A for local fixture; confirm production configuration. |

Rerun explicitly on a disposable simulator:

```sh
TEST_RUNNER_FLAPSE_QA_STOREKIT=1 bash QA/scripts/run-simulator.sh <udid> -only-testing:FlapseTests/StoreKitQualificationTests
```

The configuration is attached to the test bundle only, not the release app. The initial iOS 18.4 test could load the products but did not see a verified entitlement from its initial simulated purchase call. It passed after calling the explicit async StoreKit 2 testing method and polling for publication with a bounded test-only deadline. No production entitlement rule was relaxed. The iOS 26.5 result resembles a [reported Apple StoreKit test-host issue](https://developer.apple.com/forums/thread/826971); that similarity is not proof of the underlying cause on this Mac.

For the external gate use a clean Sandbox account and compare paywall text to the Apple sheet; test cancellation, restoring purchases, expiry, and refund. Never use a real payment. [Apple StoreKit testing](https://developer.apple.com/documentation/xcode/setting-up-storekit-testing-in-xcode) · [subscription guidance](https://developer.apple.com/app-store/subscriptions/).
