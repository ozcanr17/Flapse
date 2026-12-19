# Twelve-frame alignment stress — 2026-12-07

The previous [independent-view report](INDEPENDENT_MULTIVIEW_20261207.md) covered the category list, but had three input photos per main category, not ten. This pass tests **12 different input files for each of all 13 photo categories**, three extra 12-image adversarial series (dog, competing cats, baby with adults), and **12 moving clips** for Video. That is 192 still files and 12 clips; none contain personal photos. The 12-frame primary series use three genuinely different synthetic viewpoints, each followed by three controlled variations (translation, 0.93–1.21× scale, ±8–12° in-plane rotation, light change; additional perspective perturbation for rooms and paintings). It does **not** claim 12 independent camera positions. The mixed-family series starts with nine independent views.

## Method

- Ran the actual app renderers on the disposable iPhone 14 simulator (iOS 26.5); no physical device was used. The simulator's native Vision run cannot qualify animal and other missing semantic models. For semantic modes the exact production detector sources ran with macOS Vision, and anchors were supplied to the same iOS export path via an explicit XCTest seam. Scene modes ran natively on the simulator with no landmark replay.
- Rendered both Smart Alignment states to 480×480 MP4, with 12 ordered stills and a 30 fps output. Decoded at the midpoint of each hold. Measured human/animal landmarks separately from the alignment stage; a missing point is not silently counted. For rooms, plant and painting, independent local feature matches map hand-annotated source references into the decoded image. These audit matches never select production transforms.
- In Video, alignment is deliberately not applicable. The 12 source clips each pan and zoom, and exports are compared to source at two timestamps per clip. The test uses normal speed (4 in the existing shared setting) and matching SDR BT.709 fixture encoding; the first smoke used the wrong speed and JPEG full-range color tags, which made it an unsuitable reference for the intended geometry check.

## Results by category

Each photo category supplied **12** inputs. “Paired” counts reliable measurements in both decoded outputs, not the number originally supplied. The spatial figures are mean displacement about the measured series' centroid as a percentage of frame size. The paper test measures straight top-edge tilt in degrees.

| Category | Paired | Smart Alignment off → on |
|---|---:|---:|
| Kendim | 12/12 | 13.83% → 0.19% |
| Kişi | 12/12 | 11.58% → 0.17% |
| Çocuk | 12/12 | 13.66% → 12.93% overall; 8.79% → 0.25% across the 8 confidently matched frames |
| Bitki | 12/12 | 6.86% → 0.94% horizontal rim drift |
| Saç & Sakal | 12/12 | 13.67% → 0.20% |
| Evcil hayvan (cat) | 10/12 | 14.06% → 0.45% |
| Fitness | 10/12 | 10.96% → 0.25% |
| Hamilelik | 9/12 | 9.86% → 1.22% |
| Bebek | 11/12 | 9.20% → 0.18% |
| Kombin | 12/12 | 8.02% → 0.20% |
| Mekân & Dekorasyon | 12/12 | 17.20% → 2.81% wall/ceiling-corner drift |
| Çift Modu | 11/12 | 14.45% → 0.13% |
| Diğer (painted page) | 12/12 | 11.49° → 6.78° mean apparent tilt |
| Video (moving clips) | 12/12 clips, 24 samples per setting | Same decoded samples for both settings; max source error 0.383/255; correct order and length |

- **Room/plant defect:** visually strong matches within each viewpoint hid the fact that position reset between neighborhoods. The structural reference now links the segments only if all links are verified and the composed warps stay within budget; it does not replace good in-segment transforms. The same room series measured **17.73% with the previous Smart path → 2.81% after the fix**. Plant measured **5.77% → 0.94%** with the same off baseline.
- **Child defect:** tight classification missed corroborating youth cues; the wider context is considered only in one-face shots, while the appearance check remains on the tighter face crop. Production detector coverage improved **4/12 → 8/12** without relaxing distance thresholds. Four distant samples still kept their source framing. The separate mixed-baby series follows 8/8 visible targets and 0/4 absent targets; matched-face scatter is **22.59% → 0.25%**. Tiny differences on absent frames (maximum ≈1.1/255) come from encoding differences; no target was selected in those frames.
- **Two-cat defect:** the 4/12 usable detections from one source viewpoint no longer meet the majority required for an animal lock; the result may still stabilize the camera, but does not reposition the video around one cat. Dog is improved but not fully stable (**20.00% → 9.06%, 9/12** paired). Some large perspective changes in the page test still leave residual tilt, and large shifts can expose visibly padded edges; see the sheets below.

The focused simulator run completed **44 tests with zero failures or skips**. No hardware/Kitchen-sink app release pass is implied. Native iPhone detection, very different 3D viewpoints, long subject occlusion, diversity of real projects and 12 genuinely independent camera angles per category remain open.

[XCTest results](../test_outputs/alignment-stress-20261207/qa-final.xcresult) · [landmark metrics](../test_outputs/alignment-stress-20261207/semantic-final.json) · [structural/family audit](../test_outputs/alignment-stress-20261207/scenes-final.json) · [exports](../test_outputs/alignment-stress-20261207/final/)

[Room off](../test_outputs/alignment-stress-20261207/final/interior_decor-off-contact.png) → [Room on](../test_outputs/alignment-stress-20261207/final/interior_decor-on-contact.png) · [Child](../test_outputs/alignment-stress-20261207/final/child-on-contact.png) · [Mixed family](../test_outputs/alignment-stress-20261207/final/baby-mixed-on-contact.png) · [Page](../test_outputs/alignment-stress-20261207/final/other-on-contact.png)

## Re-run

```sh
python3 -m venv build/qa-alignment-cv
build/qa-alignment-cv/bin/pip install opencv-python-headless
build/qa-alignment-cv/bin/python QA/scripts/alignment-stress.py prepare \
  QA/test_assets/multiview-manifest.json QA/test_assets/generated/multiview-20261207 <new-fixture-directory>
xcrun swiftc -parse-as-library -O QA/scripts/probe-multiview-detector.swift \
  QA/physical-probe/ProbeSupport.swift \
  Flapse/Features/Export/{FrameAligner,SceneSimilarityMatcher,StructuralAlignment,PlanarSubjectRegistration,PetFaceLandmarks}.swift \
  -o build/qa-probe-stress
build/qa-probe-stress <new-fixture-directory>/cases.json <new-fixture-directory> > <new-fixture-directory>/host-native.json
```

Stage that folder as `tmp/qa-alignment-stress` in the **disposable simulator's app data container**. Run `MultiViewAlignmentQualificationTests/testTwelveMisframedStillsInEveryPhotoCategory` and `testTwelveMovingClipsKeepOrderTimingAndFramingInVideoCategory` with `TEST_RUNNER_FLAPSE_QA_ALIGNMENT_STRESS=1`. For the native simulator diagnostic, add `TEST_RUNNER_FLAPSE_QA_ALIGNMENT_NATIVE=1`. Copy the encoded exports out of the container and use `measure-multiview.swift` and `alignment-stress.py measure` for independent measurement.
