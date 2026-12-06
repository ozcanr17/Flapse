# Internal TestFlight exit criteria

Use the exact distribution-signed candidate that will be submitted. Record app/build, iOS, hardware, storefront, account role, permission state, and whether each step used a clean install or an upgrade. Do not use personal projects or real payments.

| Tester | Disposable scenario | Accept only when |
|---|---|---|
| New customer, iPhone 14 | Skip optional sign-in, import 9 nonaligned photos, capture one more, generate, save, relaunch | Counts and dates match, progress is visible, output plays, and the original Photos library is unchanged. |
| Power user, both phone types | Import 300+ mixed/high-resolution assets, switch projects, cancel/retry a render, lock the device mid-render | No loss or cross-project media, no stuck job or Live Activity, and successful reopen/export. Capture timing and memory separately. |
| Accessibility tester | Largest text, VoiceOver, Increase Contrast and Reduce Motion | Primary actions are available, modal focus is correct, and protected content is not read before authentication. |
| Commerce tester | Apple Sandbox only: eligible/ineligible trial, pending/cancel, success, renew/expiry, refund, restore after reinstall | Apple confirmation, displayed price/period, and verified entitlements agree. Earlier data is not deleted when status changes. |
| Two-account sync pair | Production schema, two dedicated test Apple accounts, disposal-only projects | Invites and records stay scoped to the intended account/project. Check photo data and metadata separately from locally stored video clips; do not infer clip recovery from a poster. |

Ask beta testers where they hesitated, whether the first render was useful, if any control appeared inert, and whether trial/renewal terms were clear. Record sanitized screenshots, exact steps, expected/actual and reproducibility in the defect register. Keep redacted customer material outside Git. See [physical checks](REAL_DEVICE_TEST_PLAN.md) and [release gates](APP_STORE_READINESS.md). No beta results are claimed until the signed candidate is installed and tested.
