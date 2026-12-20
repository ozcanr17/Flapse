# Flapse project map

Flapse turns photo series into shareable timelapses. Keep original media, project metadata, existing archive compatibility, opt-in iCloud behavior, and StoreKit entitlement boundaries intact.

- Open `Flapse.xcodeproj` and run the `Flapse` scheme on a simulator. List targets with `xcrun simctl list devices booted`.
- Start with the narrow relevant suite, for example `xcodebuild test -project Flapse.xcodeproj -scheme Flapse -destination 'id=<simulator-UDID>' -only-testing:FlapseTests/FrameAlignerTests`.
- `Flapse/Models` owns persisted project data; `Flapse/Features/Export` owns alignment, settings and video rendering; the release gates and evidence live under [QA](QA/README.md).
- Read [AGENTS.md](AGENTS.md) for workflow, [DESIGN.md](DESIGN.md) for UI decisions and [HANDOFF.md](HANDOFF.md) for current work. Follow [YAYINLAMA_REHBERI.md](YAYINLAMA_REHBERI.md) for signing and release.
