# Default Liquid Glass — 2026-12-07

The approved Liquid Glass treatment is part of the ordinary iOS 26 UI in both build configurations. The Debug launch argument `--liquid-glass-preview` has been retired; it is not a setting or a migration. The existing five-tab layout, swipe behavior, Arabic ordering and SwiftUI state bindings are unchanged.

- The selected tab keeps a native glass lens; foreground icons and labels stay outside the decorative glass layers.
- Studio aspect, transition and alignment, project/import cadence, and feedback topic selectors use the shared glass control. The system segmented picker is retained on older iOS, with Reduce Transparency, and at larger text sizes.
- Neutral and filled button treatments, the project detail badge and Timelapse action, theme cards, project form fields, subscription surfaces and the rhythm panel use their approved glass appearance in normal launches. The category badge has its own dark contrast backing over photography.
- Slider dimensions, media pixels, rendering settings, purchasing rules, and content/navigation state are unchanged by this rollout.

Keep the existing fallback conditions and the separation between glass and foreground content; do not restore a Debug/Release appearance split. The earlier [preview](LIQUID_GLASS_PREVIEW_20261207.md) and [refinement](LIQUID_GLASS_REFINEMENT_20261207.md) records are historical.

On iPhone 14 / iOS 26.5, 11 theme tests and seven UI tests passed without a Glass launch argument. Coverage: Arabic tab ordering and selection; light/dark project and Studio navigation; feedback and Appearance; project cadence; all six aspect ratios; speed and zoom; transition and manual alignment controls; subscription disclosure; rhythm timeline apply/reset. This does not qualify live StoreKit purchase. The unsigned generic iOS Release build succeeded, and both the Debug and Release code binaries include the native segmented control with no old launch argument.

Fallback checks passed: iPhone 14 / iOS 18.4 kept Arabic tab order and used the system feedback picker; iPhone 14 / iOS 26.5 at the largest system text size kept the Studio ratio reachable without the glass segmented control. Reduce Transparency is still checked in code but was not separately exercised on a simulator in this pass.

[Default screens](../test_outputs/default-glass-20261207/default-glass-overview.png) · [Matched project detail before/after](../test_outputs/default-glass-20261207/project-before-after.png) · [Test result](../test_outputs/default-glass-20261207/standard.xcresult) · [Release log](../test_outputs/default-glass-20261207/release.log)

[iOS 18 checks](../test_outputs/default-glass-20261207/ios18.xcresult) · [Largest text check](../test_outputs/default-glass-20261207/large-text.xcresult)
