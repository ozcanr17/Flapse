# Family subject and system render status — 2026-12-07

## Why iPhone 14 showed a square banner

The two user screenshots match the OS-owned `BGContinuedProcessingTask` title, subtitle and progress/stop/checkmark controls. Flapse submitted this task as soon as every render started, even if the user stayed in Studio. Completion marked the task successful without changing its localized working subtitle. [Apple documents](https://developer.apple.com/documentation/backgroundtasks/bgcontinuedprocessingtask) that the OS displays this task's progress in a Live Activity; its presentation is not a SwiftUI banner that Flapse can re-style.

Foreground renders now use the existing Studio progress alone. If a render is still working when the app is about to resign active, the app submits its continuation synchronously, before fully entering the background. UIKit's short background lease still covers the handoff or a scheduler rejection. Success changes the OS subtitle to “Timelapse hazır” before applying the checkmark; failure and cancellation also replace the working subtitle. The fallback ActivityKit activity is started only at the background boundary, sends no banner alert, and ends without leaving its last progress visible. Queued progress writes cannot overtake the fallback terminal state.

**Simulator evidence:** [iPhone 14 / iOS 26.5](../test_outputs/QA-family-render-seeded-20261207.xcresult), 56 test-host checks (including the fixture seed) and three UI scenarios passed. The Studio was visually checked [during](../test_outputs/family-render-attachments-20261207/3E6C0F63-663F-41E2-9149-34D84FD6D3CB.png) and [after](../test_outputs/family-render-attachments-20261207/EE60DAB6-C6D3-414D-AB85-0B21B5C6C526.png) a foreground export. The 365-photo test returned from Home after eight seconds and reached the preview without another Create tap. Cancellation, relaunch after force termination, and visibility on the Notification Center fallback were checked separately. The initial unseeded UI run lacked its disposable projects; the seeded rerun cleared all three cases. The simulator returned `BGTaskSchedulerErrorDomain 1` on the departure requests, so this verifies the fallback rather than the physical iOS system completion banner. The native background completion subtitle is verified in code against the iOS SDK, not observed on hardware.

## Subject tracking

Previously “Baby” and “Child” used the same per-photo largest-face rule as “Portrait”. The new export path establishes a subject from the series: face landmarks, category evidence for a child/baby, a small reference gallery and a margin against the runner-up. Unresolved frames have no automatic face correction and do not fall back to an adult or background. Manual alignment still has precedence. Face appearance information stays in memory during export and is not linked to a name or stored. The existing pet, body, decor, plant and generic scene pipelines are unchanged.

The nine independent family photos intentionally include a father-only opening, larger adults, swapped positions, two parents, a face turned away and different distance/angle. Expected eye regions were identified visually in the original sheet. macOS Vision with the shipping matcher selected the baby in all six visible-subject frames and declined all three negatives for both category modes. The four photos with several faces also worked when tested without any solo baby shots. The previous largest-face method selected the wrong adult in three of the six positives, had no anchor for the three-person frame, and selected an adult in all three negative frames. The existing baby-only three-angle sequence still produced all three anchors; the older-child sequence produced two, leaving the distant unconfirmed frame as is. This does not qualify every family sequence, identical-looking children, or the runtime's native models on iPhone.

A separate [iOS MP4 regression](../test_outputs/QA-family-decoded-color-20261207.xcresult) rendered a known track with two movable targets and an intentionally unmatched middle frame. Decoded pixels verified that the matches moved to the same center and the middle frame retained its original placement. This is a renderer integration check with injected anchors, not a native Vision result.

Reproduce the detector check without a phone:

```sh
xcrun swiftc -parse-as-library -O QA/scripts/probe-family-alignment.swift \
  QA/physical-probe/ProbeSupport.swift \
  Flapse/Features/Export/{FrameAligner,SceneSimilarityMatcher,StructuralAlignment,PlanarSubjectRegistration,PetFaceLandmarks}.swift \
  -o build/qa-probe-family
build/qa-probe-family QA/test_assets/generated/multiview-20261207/baby-with-parents.png
```

Synthetic internal fixture: `QA/test_assets/generated/multiview-20261207/baby-with-parents.png` (built-in ImageGen; not a production asset). Generation prompt:

> Use case: photorealistic-natural. Internal machine vision QA asset. One square contact sheet, nine independent lifelike iPhone photos in a precisely equal edge-to-edge 3 by 3 grid with zero margins, dividers or text. Same fictional fully clothed 9-month-old light brown haired baby, dark-haired mother, short-bearded brown-haired father. Different angles, scales, indoor backgrounds and clothes in every tile, no visual alignment. Row 1: (1) father alone, (2) baby alone, centered left, medium shot, (3) mother holding baby, clear large mother face left and smaller clear baby face right. Row 2: (4) father holding baby, larger father's face high right, visible smaller baby face lower left, (5) both parents and baby, clear three mutually separated faces, baby lower, (6) mother alone. Row 3: (7) mother holding baby looking completely away so only mother face is visible, (8) baby alone in lilac top, face on right, closer, (9) baby and mother on couch at wide angle, baby face on far left, bigger mother face on right. Every visible face sharp, realistic pale daylight, no duplicate photos, no markers.
