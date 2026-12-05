# Independent second pass

Separate reviewer was tasked with starting from the source without reference to primary QA results. That reviewer is not the source of primary simulator observations. Independent end-to-end simulation and its separate release recommendation remain pending until independently executed.

Completed independent work: source review of privacy, commerce, OS progress and saved media; separate macOS AVFoundation experiment with a synthetic 880 Hz tone. Passthrough with an audio mix held RMS at −21.1 dB across beginning, middle and end; two-stage AAC mix + passthrough measured −43.0/−21.1/−35.6 dB at the same positions. The compressed video SHA-256 stream hash matched both versions. This was not independent iOS testing. The primary iOS test then verified baked fades from decoded samples on iPhone 14 simulation.

Other independent findings are QA-07/08/09/12 in the defect register. In particular: Apple trial period needs external parity, an in-flight copy can race the orphan sweeper, and older widget/reminder snapshots must not reintroduce hidden project metadata.

Next-session brief: On a fresh, isolated iPhone 14 (iOS 26.5), build/launch without reading the primary verdict. Populate Photos using `scripts/load-photos.sh`; use a generated plant/room series, select out of order and import. Examine onboarding, project layout with landscape and tall photos, edit dates, render, pause/cancel/save, reopen after relaunch, delete and restore, and inspect all screenshots. Try sign-in skip, denied permissions and largest accessibility size. Use only local StoreKit simulation or owner-controlled sandbox. Then review this QA pack and retest each P1/unverified change. Submit an independent GO/CONDITIONAL GO/NO-GO with evidence and no push.
