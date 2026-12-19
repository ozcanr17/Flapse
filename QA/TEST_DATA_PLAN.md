# Test data

Two built-in ImageGen contact sheets were generated for internal qualification and visually inspected: consistent pots and improving basil foliage; consistent window, door and camera in a room progressing from unfinished plaster to furnished. Neither is a real customer time series or licensed third-party photography. No identifiable people. Treat results as internal QA material, not cleared marketing assets. See [manifest](test_assets/manifest.json).

```sh
swift QA/scripts/prepare-photos.swift QA/test_assets/generated/plant-contact.png plant QA/test_assets/generated/plant_growth 9
swift QA/scripts/prepare-photos.swift QA/test_assets/generated/room-contact.png room QA/test_assets/generated/room_renovation 9
swift QA/scripts/prepare-photos.swift QA/test_assets/generated/room-contact.png stress QA/test_assets/generated/stress365 365
bash QA/scripts/load-photos.sh <qa-udid> QA/test_assets/generated/plant_growth/*.jpg
```

For each output the script reopens the encoded JPEG to verify EXIF capture time and writes its dimensions, sequence, byte size, orientation and source tile to a local manifest. Photograph source is intentionally ignored by Git. The 365-file set repeats nine tiles at increasing EXIF dates; it is useful for load, not subject recognition or visual QA. Import stress data into a separate disposable device/library to prevent polluting the deterministic nine-image UI scenario.

Direct workspace paths returned `PHPhotosErrorDomain 3302` on both iPhone 14 simulators; copying to a fresh `/tmp/flapse-qa-media.*` directory before `simctl addmedia` worked. The library screenshot shows 15 assets: six stock simulator photos plus the nine generated plant frames.

For landscape coverage, run the preparer on the room sheet with a final `landscape` argument; it produces center-cropped 16:9 JPEGs and a later EXIF date range so they appear ahead of the plant series. Same content, classified as generated + deterministic crop. Enable the seeded picker UI test only after visually checking that the nine intended assets are the first three rows and that the iOS private-access hint is visible. The persistent scenario uses an isolated, otherwise empty store.

Source prompts (built-in ImageGen): 3×3 equal full-bleed photographic tiles; no text, watermark, framing gaps or people; constant viewpoint. Plant: same terracotta pot and kitchen sill as basil grows from sprout to mature leaves. Room: same window/door geometry, fixed apartment viewpoint, bare plaster through flooring/paint to furnishings. Generated originals remain in `generated/plant-contact.png` and `generated/room-contact.png`.

Additional built-in ImageGen fixtures reviewed visually:

- `generated/drawing-contact.png`: a locked overhead photo of the same watercolor paper on an oak desk, nine chronological stages from blank paper through pencil marks, blue washes and pines to the finished drawing. For stress testing, a completed frame is separately transformed by known roll, displacement and magnification; the ground truth is not a real camera trajectory.
- `generated/cat-views-contact.png`: the same-looking adult tabby on a blue sofa, nine independent generated viewpoints: eye-level, high and low angles, three-quarter views, tight and wide framing, off-center placement and light changes. This is a generated multi-view sequence, not a single-image warp or a real animal diary. Compare alignment-enabled and disabled exports; device pose availability is a separate measurement.

Confirm exact file geometry and EXIF with `swift QA/scripts/prepare-photos.swift <sheet> <id> <output> 9`. Prompts were for synthetic internal QA, with no people, brand marks, text or third-party photographs. Other persona sequences, high-resolution mixed orientations, corrupt inputs and DST/duplicate variants remain separate coverage items.
