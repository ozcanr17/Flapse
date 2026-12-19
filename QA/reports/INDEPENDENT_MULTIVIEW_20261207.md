# Independent multi-view qualification — 2026-12-07

## Corpus and methods

The built-in image generator made five separate nine-photo contact sheets (45 independent views, three per series). Each row changes camera position, distance and angle; many also change the actual subject state. None of the nine semantic category series reuses an affine copy of a frame. The synthetic sources are [here](../test_assets/generated/multiview-20261207/); the [exact prompts](../test_assets/multiview-prompts.md) and [tile map](../test_assets/multiview-manifest.json) are recorded separately. These are internal QA assets, not a licensed photography collection or a physical-camera recording.

Both Akıllı off/on were rendered at 480×480, 30 fps, with three stills and hard cuts. The test samples the center of each still from the encoded MP4. The simulator's original native run returned no direct semantic anchors (face/body/pet) and no couple identities; where it did not find a geometric match, those on/off videos were unchanged. That run is useful as a fallback baseline, not a semantic pass. The exact production `FrameAligner` sources were first exercised on macOS and replayed only through a simulator QA seam. The final run then used **the same production renderer and detector compiled and executed on the physical iPhone 17 Pro Max**, with no replayed landmarks. Independent macOS Vision remeasured the iPhone MP4s after decoding. The three scene rows use directly inspected native outputs, not replay.

## Category-specific changes and verification

- For **Fitness, Hamilelik and Kombin**, the detected visible joint envelope limits zoom when a proposed pan would clip the already-present head, wrists or feet. Size change is not normalized away. For distant or unusually tilted shots, body/pet framing may show a deliberate edge fill to avoid cropping recoverable features.
- **Çift Modu** keeps the detected left/right identities, uses the median midpoint of the two faces across the series, and does not mirror the whole photo as edge padding. The middle swapped photo was recognized and corrected; the first and third were not flipped.
- **Bitki** falls back to horizontal foliage alignment only when scene overlap is weak and the series has a consistent usable foliage reference; does not align the vertical leaf tip or force a common subject height. **Mekân & Dekorasyon** can follow the shared wall–ceiling junction with position-only adjustment if full-image matching is unsafe. This does not correct 3D parallax.
- **Diğer** can infer clipped page corners from visible strong border segments. Stable planar matches can use a bounded projective correction instead of an affine average of near and far edges. Ordinary scene registration remains available if this evidence is absent.
- **Evcil hayvan** uses independent body detections to prevent a high-confidence pose from locking onto a different, background animal. In the similar two-cat challenge the old output followed the background cat. The revised device run detected no unique face in the first and third photos; the single valid detection in the middle could not establish a track. It kept the original framing. Single-cat and dog source landmarks remained available 3/3 on the device. The common nose target now adapts within restrained bounds to reduce excessive padding at strong camera angles.
- **Video** does not run photo alignment. A two-clip MP4 regression checks that both off-center markers remain in their original position as the clips play in input order, even if the composer is given the smart-alignment flag.

The per-category JSON contains the number of actually paired landmarks; a missing independent measurement is not silently counted as a pass. For the three scene cases see [manual coordinates](../test_assets/multiview-scene-review.json): horizontal pot center drift was about **5.6% → 1.9%**, the ceiling-corner drift about **16.6% → 2.6%**, and mean absolute top-edge angle **6.4° → 1.1°**. These are approximate visual QA readings from 240-px decoded panels, not physical camera ground truth. Original photographs were not edited.

| Category | Mean matched landmark scatter, off → on | Independent measurements |
|---|---:|---:|
| Kendim | 13.34% → 0.06% | 3/3 |
| Kişi | 9.68% → 0.24% | 3/3 |
| Çocuk | 12.77% → 0.16% | 3/3 |
| Saç & Sakal | 12.69% → 0.08% | 3/3 |
| Evcil hayvan — cat | 3.73% → 0.30% | 2/3 paired; remaining nose visually checked |
| Evcil hayvan — dog | about 16.9% → 2.0% visually | Only one automatic paired measurement; noses in all three rendered stills manually checked |
| Evcil hayvan — two-cat composition | no automatic lock after ambiguity detection | 0/1/0 source detections, natural framing retained; not animal re-identification |
| Fitness | 14.81% → 0.22% | 3/3 |
| Hamilelik | 16.37% → 2.52% | 3/3 |
| Bebek | 8.58% → 0.18% | 3/3 |
| Kombin | 5.34% → 0.11% | 3/3 |
| Çift Modu | 13.76% → 0.24% | 3/3; actual swapped middle photo mirrored |

Scatter is mean distance to each series' own centroid in normalized canvas units, over the paired measurements only. See [raw per-frame values](../test_outputs/multiview-20261207/device-verified/independent-measurement.json), [physical outputs](../test_outputs/multiview-20261207/device-verified/) and the independent [Video check](../test_outputs/multiview-20261207/device-video/video-qualification.txt). That device check found identical per-clip match errors **[1.55, 0.79]** with the flag off/on, compared with input separation **53.51** on the 0–255 luma scale. The focused iOS regression suite passed **62 tests** with zero failures or skips (`QA-independent-views-verified-20261207.xcresult`). The unsigned `build/Flapse-QA-independent-views-verified-20261207.xcarchive` is arm64; no remote push or production change.

## Reproduction and device gate

```sh
xcrun swiftc -parse-as-library -O QA/scripts/probe-multiview-detector.swift \
  QA/physical-probe/ProbeSupport.swift \
  Flapse/Features/Export/{FrameAligner,SceneSimilarityMatcher,StructuralAlignment,PlanarSubjectRegistration,PetFaceLandmarks}.swift \
  -o build/qa-probe-native-multiview
build/qa-probe-native-multiview QA/test_assets/multiview-manifest.json QA/test_assets/generated/multiview-20261207
xcrun swiftc -parse-as-library QA/scripts/measure-multiview.swift -o build/qa-measure-multiview
build/qa-measure-multiview QA/test_assets/multiview-manifest.json <directory-with-the-decoded-iOS-exports>
```

On a disposable iOS simulator, put the five PNGs and `manifest.json` under the app's `tmp/qa-multiview`; opt in with `TEST_RUNNER_FLAPSE_QA_MULTIVIEW=1` and run `MultiViewAlignmentQualificationTests`. To measure the split path, also stage the macOS detector JSON as `host-native.json` and opt in via `TEST_RUNNER_FLAPSE_QA_MULTIVIEW_HOST_LANDMARKS=1`. Never use the replay mode as evidence of native iPhone detection.

The signed standalone **Flapse Alignment QA** (`rozcan.FlapseAlignmentQA`) passed on the paired iPhone 17 Pro Max, using an existing local development profile. It compiles the same matcher and renderers but has no Photos access, project container, or CloudKit capabilities. The user's actual Flapse bundle was not modified. Initial launch was blocked by the locked device; after connection resumed, the latest probe reported **Complete: 15 photo series + video** and its own output files were retrieved. These tests do not cover the user's private cat project, TestFlight signing or every unconstrained viewpoint.
