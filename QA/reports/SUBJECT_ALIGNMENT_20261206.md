# Subject alignment and shareable framing — 2026-12-06

## What failed

The prior pet path could center the eye pair, a changing average of visible head points, or an estimated point in a body box. Those are not the same anatomical reference. When detection failed, registering the sofa or floor did not put the pet's face in the same position. The previous simulator export of nine different cat views showed no improvement. Other categories could substitute a different photo's median position for the current source landmark. Reframing a growing body using a constant target height could also hide the intended change. Scene matching used the crop of a 3:4 intermediate even when the output used a different aspect.

## Product behavior

- Pet projects use the nose plus corroborating eye/ear landmarks, even when a profile hides one eye. A missing face can be retried on a detected animal crop; the crop itself is never treated as the face. A short gap can be filled only if local texture near the landmark agrees, not solely because the room matches. Similar-size distinct pets in one detection are treated as ambiguous. This is not individual animal re-identification across different photographs.
- Person/self, child, baby, and hair projects use human face landmarks without blending unrelated foreground boxes into the track. Fitness, outfit and pregnancy follow the torso or belly without directly scaling their measured height. Couple mode keeps its mirrored/fit behavior and follows the midpoint when both faces are known. Plant, interior and Other use confident scene registration to correct camera motion without forcing the subject's measured growth to a fixed size. Video-clip projects retain their existing joining behavior.
- Registration and rendering use the same output aspect. Weak or implausible transformations are rejected. The renderer prefers a bounded full-bleed crop and, when needed, fills only from the transformed photo's edge pixels. The first draft mirrored the whole scene and produced distracting duplicate cat shapes; the final filmstrip was checked for these. Original photographs and existing MP4 files are unchanged.
- For a large, recurring plane in Other (paper, canvas), the first frame's outline takes priority over the painted interior. Later frames can verify visible horizontal and vertical edges even if a corner leaves the frame. At least two thirds of the series must support the plane; otherwise the normal scene path remains. A matching shape alone is not sufficient: edge contrast at the projected boundary is checked.

## Evidence

- Nine independent synthetic photos, including close, distant, overhead, profile, off-center and rolled shots. The shared production Vision code found usable face anchors on **9/9** images on macOS. On iOS 26.5 Simulator, both default and CPU-selected requests failed with Vision Code 9 and explicit missing weight errors. The macOS measurements were supplied only to an opt-in iOS integration test; they are not bundled with Flapse.
- The actual iOS MP4 created using those landmarks was decoded independently: **8/9 paired noses**, with mean scatter around the series center **21.47% → 0.36% of the canvas**. This verifies the face-to-video render stage and the shared detector on macOS, not native iPhone detection. [Filmstrip](../test_outputs/qa-subject-alignment/cat-edge-finished-contact.png) · [MP4](../test_outputs/qa-subject-alignment/cat-views-edge-finished.mp4) · [decoded measurements](../test_outputs/qa-subject-alignment/cat-edge-finished-measurement.txt).
- The full controlled suite rendered and decoded the 13 photo categories with translation/roll/zoom inputs and a mirrored couple control. The center-luma difference improved for each; this is geometry evidence, not proof of recognition on 13 real changing subject diaries. [Per-category scores](../test_outputs/qa-subject-alignment/alignment.txt) · [strong room and drawing transforms](../test_outputs/qa-subject-alignment/strong-scene-motion.txt).
- Actual exported frames for a growing synthetic subject retained the programmed 57 px and 123 px heights (within test tolerance) for plant, fitness and pregnancy framing. Tests also cover one-eye occlusion geometry, eye ordering, output corner coverage, missing-frame local rejection and manual target tracking.
- Separately exported nine distinct stages each of basil growth and a watercolor developing from blank paper to the finished painting, with known camera motion added independently to each photo. In decoded plant MP4s, pot centroid scatter went **6.90% → 2.26%** while the late green-area measurement stayed at **44.6%**. In drawing, planned camera-motion error over four known control points fell **10.19% → 6.80%**, and the blank → painted progression was measured in the decoded MP4 and visually checked. Four-corner detection on decoded frames was not reliable under clipping; the drawing geometry metric is measured on the production plan, not rediscovered corners. [Plant MP4](../test_outputs/qa-subject-alignment/changing-plant-on.mp4) · [Drawing MP4](../test_outputs/qa-subject-alignment/changing-drawing-boundary-final.mp4) · [Measurements](../test_outputs/qa-subject-alignment/changing-journeys-boundary-final.txt).
- Combined iPhone 14 / iOS 26.5 simulator suite after the planar change: **56 passed, zero failed or skipped** (`QA-subject-and-growth-final-20261206.xcresult`). The final cat video stream hash matched the inspected filmstrip's source MP4. The cat, plant and watercolor MP4s passed complete independent FFmpeg decoding.
- Final unsigned `build/Flapse-QA-subject-growth-20261206.xcarchive` passed the arm64 bundle check: app and widget privacy manifests were present, with no staged QA landmarks, fixture directory, or StoreKit test configuration.

Reprobe the Swift detector using the same nine-view 30 fps control:

```sh
xcrun swiftc Flapse/Features/Export/PetFaceLandmarks.swift QA/scripts/probe-pet-face.swift -o /tmp/flapse-probe-pet
/tmp/flapse-probe-pet <unaligned-control.mp4> > cat-native-macos-anchors.json
swift QA/scripts/inspect-animal-motion.swift <unaligned-control.mp4> <aligned-export.mp4>
```

For the renderer-only integration, put the JSON next to the opt-in media fixtures in the disposable simulator and enable `TEST_RUNNER_FLAPSE_QA_HOST_PET_ANCHORS=1` and `TEST_RUNNER_FLAPSE_QA_MEDIA=1`. Do not carry this input to a product acceptance test.

## Device gate remains open

The paired iPhone 14 and iPhone 17 Pro Max could not establish a device connection. Retest the owner's original series and the independent nine-view control on the same physical build with Smart Alignment on/off and identical aspect/zoom. Filter Xcode's device console for `SmartAlignment`: category, frame count and detected/followed/registered counts are logged without image data, names or file paths. Include a two-pet/occlusion test and real growing project at portrait and landscape ratios. Confirm the exported MP4, not just the Studio settings; regenerate older exports to see the new behavior.

## Follow-up: isolated detection gap

When Vision missed one frame and the subject moved independently of a stationary background, the old recovery checked only the global camera transform. The missing frame therefore jumped back to its unaligned crop. The new search matches a small textured patch around a directly detected landmark; it compares distinct candidate positions and rejects close-scoring duplicates. If both neighboring detections can infer the position, the locations and scales must agree. A single-sided match needs higher confidence. It does not use a recovered location as a new template or guess the location of a fully hidden face.

An iPhone 14 / iOS 26.5 simulator integration test withheld the center detection while the subject moved relative to a fixed background. Decoding the actual MP4 measured **11.64% → 0.40%** position drift (`QA-subject-gap-red-20261206.xcresult` vs `QA-subject-gap-regression-20261206.xcresult`). A separate two-copy fixture explicitly detected ambiguity and did not apply any correction. **58 tests passed** in the combined suite. [MP4](../test_outputs/qa-subject-alignment/subject-gap-aligned.mp4) · [measurement](../test_outputs/qa-subject-alignment/subject-gap-drift.txt). This does not replace the physical-device gate; renewed connection attempts timed out.

Latest unsigned archive: `build/Flapse-QA-subject-continuity-20261206.xcarchive` (arm64, app and widget privacy manifests present, no gap fixture or StoreKit test configuration in the shipped bundle).
