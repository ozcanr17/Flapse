# Ball Sports — local qualification, 2026-12-20

Only local development was authorized at the end of this session. No archive was uploaded, no internal group changed, and no App Review submission was made. The baseline was `60b7f04` plus local changes. This report does not qualify a signed physical-device build.

## Behavior

- Ball Sports is a photo category, not a stabilizer for imported video clips. The Apple-distributed Core ML detector supplies sports-ball candidates; contours and radial edge evidence find the ball's actual outline instead of taking a detector box or an internal panel as its diameter. The app uses a uniform transform to align to the canvas center and 14% of its shorter side before the user's global zoom.
- Manual alignment uses the frame's normalized center and selected circle diameter. In Apply to All, the detector matches the region using appearance when available and leaves uncertain frames unchanged. Original project photo data is not rewritten. Edge extension fills newly exposed areas when the source is too cropped to cover the export.
- If no trustworthy ball is returned for a frame, the renderer keeps its normal framing. Multiple indistinguishable balls, extreme crops, occlusion, and long photo sets still need broader qualification. Do not claim reliable locked identity across every multi-ball scene.

## Evidence

iPhone 17 Pro simulator, iOS 26.5; Xcode 26.6. `build/sports-local-try3.xcresult`: **65 unit/integration tests and 2 UI tests passed**. Local scene inputs: six positive volleyball frames (four exported originals, two deliberate shift/scale crops) and one negative frame from the supplied reel; one soccer and two basketball photos from independent public sources. No test replayed injected model anchors as evidence of detection. The separate renderer regression deliberately injects known anchors and measures exact decoded MP4 placement, including preservation of a no-match frame.

| Input | Center error (fraction of true diameter) | Relative measured diameter error |
|---|---:|---:|
| Volleyball, 6 frames | ≤3.5% | ≤4.3% |
| Soccer, 1 frame | 1.9% | 4.2% |
| Basketball, 2 frames | ≤3.2% | ≤1.7% |

Figures are relative to manually estimated labels at the test resolution, not production accuracy guarantees. First native pass with a generic classifier missed every ball; the first object detector pass localized balls but often measured internal panels. The final outer-boundary check corrected those cases. The six positive volleyball frames were also composed into a real MP4 with the production detector, and the decoded comparison was visually inspected. The round-trip regression obtained 56 px circles on a 400 px square canvas, with 2 px center and 3 px diameter tolerances.

The UI tests used actual app navigation to create Ball Sports without Pro, then used a seeded fixture with the existing **Debug-only** Pro override to exercise manual alignment, resize, Apply to All and render. This is not evidence of a real Pro purchase. Inspect the paired local screenshots in `build/sports-ui-final/manual-ring-comparison.jpg` and generated output in `build/sports-qa/sports-reference-output.mp4`. Keep both out of source control.

## Rerun

Use a disposable simulator. Stage the locally authorized stills and their annotated `labels.json`, plus public photos and `public-labels.json`, under the app sandbox's `tmp/qa-sports`. The local manifests and stills from this run live in ignored `build/sports-qa`. Run `SportsBallAlignmentTests`. Set `TEST_RUNNER_FLAPSE_QA_SPORTS_SEED=1` only on that QA machine to seed a local project. Then set `TEST_RUNNER_FLAPSE_QA_SPORTS_UI=1` to run the two `SportsAlignmentUITests`. Verify hardware inference, device memory, difficult multi-ball scenes, varying aspect ratios, and real StoreKit separately before release.

Public stills: [Air Force/UNLV, Staff Sgt. Larry E. Reid Jr.](https://commons.wikimedia.org/wiki/File:Justin_Hammonds_layup_-_Air_Force_at_UNLV_basketball_1-31-2015.jpg), [Holloman soccer, Airman 1st Class Chase Cannon](https://commons.wikimedia.org/wiki/File:Soccer_match_(15102366179).jpg), [Texas State/Air Force, Trevor Cokley](https://commons.wikimedia.org/wiki/File:Texas_State_vs._Air_Force_(49065470062).jpg). These were locally downscaled for QA only.
