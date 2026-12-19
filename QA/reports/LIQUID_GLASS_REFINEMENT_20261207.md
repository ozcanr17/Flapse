# Liquid Glass refinement — 2026-12-07

This report describes the refinement at the time it was tested. The [subsequent rollout](LIQUID_GLASS_DEFAULT_20261207.md) made the broader control treatment permanent as well.

The standard iOS 26 app uses a clearer tab bar and a native selection lens. Keep the lenses in a decorative background so icons are not refracted. The five buttons, hit targets, drag-to-select, fixed RTL order, and tab change logic are unchanged. The expanded form/control experiment remains opt-in. Shared cards have less surface tint and glass controls have a quiet rim; the opaque Reduce Transparency treatment and pre-iOS 26 styling are still available.

Studio Speed and Zoom keep the native SwiftUI sliders and bindings. The [visual effect](https://developer.apple.com/documentation/swiftui/visualeffect) scales their appearance vertically to 90% without changing the row layout. In matched 3× iPhone 14 screenshots, both white thumb centers measured 72 px before and 64 px after, with unchanged center positions. A discarded larger frame added unwanted spacing. Do not put a taller minimum frame on the slider to compensate: an outer frame does not grow the native track's touch behavior. The interaction smoke test checks normal adjustment and dragging 10 pt below the thumb center. It does not qualify every point of a 44 pt touch target.

Evidence is in `QA/test_outputs/glass-refinement-20261207`. Baseline frames come from the previous [normal theme launch](../test_outputs/preset-themes-20261207/presets.xcresult), using the same seeded project, themes and simulator; no user media was used.

iPhone 14 / iOS 26.5: 11 theme tests and three UI tests passed. The UI tests confirmed both slider gestures in light and dark and kept all five tab targets reachable, including fixed order and destinations in RTL with and without the preview flag. The unsigned generic iOS Release build passed. Reduce Transparency and older-system fallback code paths were preserved, not separately exercised for this pass.

[Light before/after](../test_outputs/glass-refinement-20261207/comparison-film_negative.png) · [Dark before/after](../test_outputs/glass-refinement-20261207/comparison-fjord.png) · [Test bundle](../test_outputs/glass-refinement-20261207/qualified.xcresult) · [Release log](../test_outputs/glass-refinement-20261207/release.log)
