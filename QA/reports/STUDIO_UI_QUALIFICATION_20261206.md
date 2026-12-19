# Studio and interaction qualification — 2026-12-06

Scope: local Flapse working tree, Xcode 26.6, iOS 26.5 simulators (iPhone 17 Pro Max with Dynamic Island and iPhone 14 without it). This extends [media qualification](MEDIA_QUALIFICATION_20261206.md), not a fresh execution of [every release scenario](../TEST_MATRIX.md). Dedicated local stores contained only QA data. Debug Pro was used for access to existing test projects and controls, not to qualify purchase or restore.

## Reported studio defects

- **Project title in the status area.** The supplied iPhone 17 Pro Max screenshot showed the previous project title behind the clock and Dynamic Island over the dimmed presenting screen. The separately captured baseline did not reproduce that particular scroll position. The native sheet was retained; while it is presented, its backing project content is visually and accessibility-hidden, leaving the theme canvas under the system status area. The project title comes back when the studio closes. No change to what is saved or to project navigation.
- **White/gray placeholder instead of a themed preview.** Reproduced on iPhone 17 Pro Max. The preview task could start before the frame snapshot, with an unchanged task key afterwards. The idle card now uses a subtle accent and secondary-color tint over the current theme surface, with theme ink for the copy. It decodes a 320 px grid-sized image only after the snapshot and shows it as a small thumbnail, rather than coloring the whole card with it. During loading or when the source is missing, a film icon uses the same theme. The actual output player still shows the rendered video.

[Baseline on iPhone 17 Pro Max](../test_outputs/studio-before-attachments/film_negative.png) · [First revision, light theme](../test_outputs/studio-theme-17-attachments/film_negative.png) · [First revision, dark theme](../test_outputs/studio-theme-17-attachments/fjord.png). The brown thumbnail was the last image in a timed sequence of nine solid images used to identify cuts. The user rejected that visual treatment.

### Logo revision

This revision used the existing Flapse mark with the current palette's accent and contrast-aware mark color. The card has a flat, mildly tinted theme surface with no gradient or project thumbnail. The label stays Dynamic Type-aware, and the layout can reduce the mark on short previews. The extra photo decode for idle state was removed. See below for the subsequent canonical logo revision.

On iPhone 14 / iOS 26.5, the light/dark presentation and six-ratio-and-control tests passed in `QA-studio-logo-14-20261206.xcresult`. The separate largest system text test passed. Visual checks: [light](../test_outputs/studio-logo-14-attachments/film_negative.png) · [dark](../test_outputs/studio-logo-14-attachments/fjord.png) · [16:9](../test_outputs/studio-logo-14-attachments/16x9.png) · [largest text](../test_outputs/studio-logo-largest-14-attachments/largest.png).

File-audio creation initially missed the button because XCTest reported it as hittable under the navigation bar. With the button scrolled fully into view, the [finished player](../test_outputs/studio-logo-render-14-attachments/finished.png) and its save actions appeared after a single tap, in `QA-studio-logo-render-14-20261206.xcresult`. The produced MP4's video and audio streams decoded without error. No UI or render behavior was changed to make that test pass.

### Brand orientation and filled controls

The user pointed out that the aperture geometry was mirrored relative to AppIcon and that dark text on colored buttons was visually wrong. The shared vector's six blades now point the same way as the icon. Idle and rendering use the same green/white mark, while the idle card itself still follows the selected theme.

The shared primary ButtonStyle and custom solid-accent controls now use white on chromatic fills. The actual control fill is adjusted for contrast, leaving the chosen theme accent itself intact elsewhere. A near-white fill uses dark ink without changing the fill. Reduce Transparency uses the same opaque primary-button fill rather than showing white text over an uncolored theme surface.

On iPhone 14 / iOS 26.5, Studio presentation in both themes passed, as did the Start → Rendering → Cancel → Idle test. Visually inspected: [light](../test_outputs/brand-and-controls-14-attachments/studio-presentation-film_negative.png) · [dark](../test_outputs/brand-and-controls-14-attachments/studio-presentation-fjord.png) · [rendering](../test_outputs/brand-and-controls-14-attachments/studio-brand-rendering.png). Unit checks verify the top aperture blade's direction and the filled-control foreground/background contrast for every preset and representative custom tints.

The full journey's first run opened the second-project form instead of the paywall with a leftover Debug Pro preference. Disabling that override for the free-flow test restored isolation. All 10 theme/logo unit tests and the full UI journey passed in the rerun `QA-brand-theme-and-journey-14-20261206.xcresult`. This is not a production subscription test.

### Export labels, outro and share captions

- Date and note labels now use a shared, translucent rounded plate. Placement stays inside the selected corner and labels do not carry into the outro. [Decoded photo-timelapse frame](../test_outputs/export-final-26-attachments/photo-timelapse-date-and-note-plates.png) · [Decoded rotated clip frame](../test_outputs/export-final-26-attachments/rotated-video-clip-with-note.png).
- Both renderers append a 2-second outro (previously 3 seconds, equivalent to 1.5× playback speed). The selected locale is captured before rendering; the Flapse brand stays unchanged. Localized copy and drafts were checked against the English, German and Arabic bundles.
- Studio shows an immediate local draft in the current language. A compatible, ready Apple Intelligence model can improve it. When the model is unavailable, errors or returns an empty answer, the draft remains copyable. [Share and copy evidence](../test_outputs/export-final-26-attachments/share-caption-draft.png).
- The original video-label export path failed on iOS 26.5 and hit an IOSurface/Core Animation crash when reproducing with a clean video-only fixture on iOS 18.4 and 26.5. The label path now renders bounded transparent plates with Core Image; the no-label path keeps the system compositor. The iOS 26.5 final suite passed 18/18 and checked the labeled MP4 duration, placement, rotated input framing, removal of labels during the outro, soundtrack muxing and caption action. Physical-device HDR behavior is not qualified.
- The iOS 18.4 retest also passed 3/3: annotated MP4 and outro duration, rotation without framing regression, and locale-specific copy. Final result bundles: `QA-export-final-26-20261206.xcresult` and `QA-export-final-18-20261206.xcresult`.

## Other completed checks

- **Batch metadata:** Select three photos, update dates with one tap, select again, and clear locations with one tap. The resulting read-only local SQL check gives 3 entries, 1 distinct capture date, 0 non-null coordinates and 0 non-null place names.
- **Manual rhythm:** Open the built-in soundtrack's timeline, move a cut to another beat, adjust the audio start, apply, reopen and reset. This complements the earlier strict-decode-verified imported WAV export and does not claim correctness for every track.
- **Theme colors:** The seven `AppThemeTests` passed, including contrast checks for the six presets. This is not a screen-by-screen audit for every arbitrary accent color.
- **Arabic:** All five tab buttons remained reachable in their original relative positions. Projects, Saved, Settings and Home switched to the expected selected state. The iPhone 17 Pro Max presentation test also verified dismissal with the close button and with the native sheet gesture.
- **Small-screen studio controls:** The final iPhone 14 run verified selection and actual preview dimensions for 3:4, 9:16, 9:18, 1:1, 4:3 and 16:9, with horizontal margins intact. Speed and zoom changed, turning on the date stamp exposed its position control, and submitting the note applied it. Earlier runs caught an aspect change that had reached the picker but not the preview; the preview resizes directly without an additional animation.
- **Largest text:** With the iPhone 14 simulator's system size explicitly set to its maximum, the caption grew past the test threshold and remained completely inside the screen. The Create control and the close action remained reachable. The [largest-text screenshot](../test_outputs/studio-system-content-size-14-attachments/largest.png) was visually inspected. This qualifies the tested Studio path, not each setting or VoiceOver.
- **Archive and photo edits:** All 18 archive/editor regression tests passed on iPhone 17 Pro Max. This covers typed folder and compressed round trips, archive integrity rules and photo transforms, not cross-device transfer.
- **Files and one-tap rendering:** Both native Files destinations saved on iPhone 17 Pro Max in `QA-studio-archive-and-audio-17-20261206.xcresult` (2/2). The compressed file was 1,898 bytes, and `aa list` opened it and listed the manifest and all nine JPEGs. The browsable folder has nine dated photo entries in its manifest (the QA project contains no video clips). The other successful UI test selected an uneven-beat WAV from Files and reached video preview after one tap on Create. Actual AAC output cut timing is measured in the separate media report.
- **Release build (pre-logo revision):** `build/Flapse-QA-studio-theme-20261206.xcarchive` is an unsigned arm64 Release build of the earlier thumbnail design. The app and widget privacy manifests are present; the archive inspection found no StoreKit test config or QA fixture/debug override strings. Repository release preflight passed. This archive is not proof of a release build of the logo revision.

## Unqualified

Not every tap, combination or lifecycle state has been exercised. Still required: signed TestFlight on both physical device types (first-use prompts, Lock Screen and Dynamic Island, alert combinations, cancellation under suspension, camera and Face ID), current App Store Connect sandbox products/prices/trial and restore, two-account Production CloudKit, iPad and minimum-OS coverage. Full VoiceOver, storage-pressure and real-world category/scene recognition remain incomplete. No App Store submission, commit or push was performed in this pass.

## Rerun

Seed only a disposable simulator as described in the [media report](MEDIA_QUALIFICATION_20261206.md#rerun). Run the Studio XCTest methods in `MediaLifecycleQualificationTests` with `TEST_RUNNER_FLAPSE_QA_MEDIA_UI=1`. For the largest-text test, set the simulator itself with `xcrun simctl ui <qa-udid> content_size accessibility-extra-extra-extra-large` and restore its previous category afterward. A launch argument alone can leave the caption in the standard size; the test rejects that result. The native archive save test writes two synthetic fixtures to the simulator's Files provider, so use a clean QA destination.
