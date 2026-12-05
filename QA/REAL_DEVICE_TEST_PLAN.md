# Physical device and TestFlight gates

Use a physical iPhone 14 and a Dynamic Island model with the same candidate build. Keep unrelated personal data out of screenshots. Record OS/build, action sequence, outcome and elapsed time.

1. On clean install, skip sign-in and make a Plant project; import 9 items through Photos; deny optional location, then test when allowed. Capture and retake with both cameras, change zoom, verify preview and saved orientation/mirroring. Repeat in low light.
2. Load a mixed-orientation 300–500 high-resolution photo set. Enter and leave the timeline repeatedly, edit two photos, verify chronology, and compare Allocations/Time Profiler. Inspect memory warning recovery and thermal conditions.
3. With notifications/Live Activities enabled, start a multi-minute render on iPhone 14; home, lock, wait, unlock, reopen and save. Repeat with cancel/restart; verify iOS indicator clears or record its expiry. Force-quit a disposable render and verify it does not silently restart. Test the older-iOS grace-period path separately.
4. Play and inspect the exported video including first/last frame, audio fades and representative beat transitions. Save to Photos, share to Files, import folder and single-file archive as separate projects; compare original dates/locations/counts.
5. Verify biometric success, deny and passcode fallback for Hidden/Recently Deleted. Restore a disposable photo and delete one isolated project without affecting others.
6. Owner: after production schema deploy, use two test accounts for CloudKit and invite sync; test airplane mode, reconnection, duplicate-free relaunch and previous build upgrade. Confirm external widget and reminder delivery.
7. After owner uploads the signed candidate to internal TestFlight, verify subscriptions with sandbox transactions only: purchase/restore/expiry/refund and reinstallation. Invite first-time, power and accessibility testers. Ask where they hesitated, whether the first result was useful and whether pricing/renewal was clear. Include repro steps, build, model and redacted screenshots in feedback.

No physical-device or TestFlight check is considered passed from simulator output.
