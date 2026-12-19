# Liquid Glass presentation experiment

This is the historical opt-in experiment. The [default rollout](LIQUID_GLASS_DEFAULT_20261207.md) supersedes its launch instructions: the approved iOS 26 controls are now built in and the flag has been retired.

An opt-in, Debug-only comparison in the existing Flapse screens. The reference is [Liquid Glass UI](https://liquidglass.onemorethink.dev/tr/docs), a React/WebGL2 component collection. No web renderer, library, shader or package was imported. The experiment uses native [SwiftUI Liquid Glass](https://developer.apple.com/documentation/swiftui/applying-liquid-glass-to-custom-views), adapting the selection-lens and photo-badge ideas to the project’s existing visual language.

- **Five-button tab bar:** a neutral glass body and an independent selection lens. Same icons, ordering, actions, drag-to-select and screen transitions.
- **Project detail:** a clear capsule for the category above the cover, with a contrast scrim; a quiet tinted glass surface for the existing Timelapse action. Navigation, camera and access rules stay unchanged.
- **Studio:** the same six aspect ratios and selection binding, presented with a moving glass lens. The primary action, sliders, export logic and paywall are unchanged.

## Enable or undo

Xcode → Product → Scheme → Edit Scheme… → Run → Arguments → **Arguments Passed On Launch**: add `--liquid-glass-preview` and run the Debug app on iOS 26 or later. Remove/uncheck it and relaunch to restore the existing rendering. This is not a persistence setting. Release builds, earlier iOS, and Reduce Transparency keep the established UI. The ratio control also falls back to its system picker at larger text sizes. Reduce Motion disables the added lens animations.

Only presentation code and opt-in QA coverage changed. No production package, commit, push, release or media migration is required to turn the preview off.

## Simulator comparison

On a disposable iPhone 14 / iOS 26.5 simulator, one automated journey exercised the existing design and the preview in both Negatif (light) and Fiyort (dark). It checked the five tab hit targets, tab selection, the existing project actions, the 16:9 studio binding and dismissal. Twelve screenshots were captured. In the first visual pass the material blurred foreground glyphs; the final pass separates the material into a decorative background so the actual controls stay sharp. This is a preview and visual interaction smoke test, not a rendering benchmark or a full accessibility audit.

Left is current; right is preview:

- [Comparison details](../test_outputs/liquid-glass-preview-20261207/accepted/liquid-glass-details.png)
- [Tabs: light](../test_outputs/liquid-glass-preview-20261207/accepted/tabs-film_negative.png) · [dark](../test_outputs/liquid-glass-preview-20261207/accepted/tabs-fjord.png)
- [Project: light](../test_outputs/liquid-glass-preview-20261207/accepted/project-film_negative.png) · [dark](../test_outputs/liquid-glass-preview-20261207/accepted/project-fjord.png)
- [Studio: light](../test_outputs/liquid-glass-preview-20261207/accepted/studio-film_negative.png) · [dark](../test_outputs/liquid-glass-preview-20261207/accepted/studio-fjord.png)
- [Passing UI comparison](../test_outputs/liquid-glass-preview-20261207/comparison-sharp.xcresult)

## Expanded experiment

The same launch argument now also enables the unified control treatment. The five positions in the main tab bar and its drag-to-select remain fixed. The shared segmented-control view supplies the lens presentation to Studio aspect/transition/alignment, editing/import cadence, and feedback topics, keeping all original selections and callbacks. Shared surfaces carry the treatment through primary buttons, chips, form fields, appearance cards, purchase options and the rhythm panel. Photo/video pixels, scanning grids, long-text rows, system menus and the behavior of native switches/sliders are not replaced.

The original controls still run with the flag off, and the segmented control keeps the system picker on older iOS, with Reduce Transparency, or at larger text sizes. No asset, application-data migration or dependency is needed.

Verified on iPhone 14 / iOS 26.5: tab order and destinations in Arabic, four enabled/disabled light-and-dark comparison journeys, feedback topic selection, appearance cards, editing cadence, Studio transition selection, and opening/dismissing Manual Alignment without changing a project. The initial unsigned Settings run initialized CloudKit without its entitlement; the Settings/Feedback check subsequently passed with the app’s existing in-memory UI-test route. This does not cover real CloudKit, all themes, or every system modal.

- [Navigation, Studio and project editor](../test_outputs/liquid-glass-expanded-20261207/navigation-and-controls.png)
- [Settings](../test_outputs/liquid-glass-expanded-20261207/appearance.png) · [Feedback](../test_outputs/liquid-glass-expanded-20261207/feedback.png)
- [Successful form and Studio interactions](../test_outputs/liquid-glass-expanded-20261207/expanded-forms.xcresult)
