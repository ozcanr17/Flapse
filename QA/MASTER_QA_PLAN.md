# QA plan and personas

Run the matrix on an isolated iPhone 14 first. Start from a clean installation for onboarding, record both empty and populated states, exercise each negative path with disposable fixtures, then repeat modified flows in the same device/language/appearance. Update the matrix per scenario; one positive run does not close variants. Simulator media timing is useful for relative diagnostics but is not a device SLA.

| Persona | Primary journey and failure probes |
|---|---|
| First launch / impatient | Skip Apple sign-in, create first project, cancel creation, tap import once after returning from picker; back out during loading and retry |
| Plant / creative / sunset | Select reverse-order dated photos, verify timeline chronology and dates, generate preview, save and reopen; test one and two frames |
| Renovation / construction / workspace | Import mixed orientations, compare endpoints, manually correct registration, export original archive and reimport separately |
| Portrait / fitness | Use synthetic subjects only, test matching vs similarly framed wrong subjects, crop/date-edit, hide/unlock/restore, then test 365 frames |
| Existing library / power user | Cancel picker; correct a selection; repeated and duplicate imports; two projects; delete/restore with isolation; return during render and relaunch |
| Prospective subscriber | Review price, period and trial eligibility, cancel purchase, simulate renewal and restore locally, verify paid access and expiry without content loss |
| Accessibility-dependent | Largest Dynamic Type, VoiceOver order, Increase Contrast, Reduce Motion, light/dark; open sheets with keyboard, verify escape and 44 pt targets |

UI standards: use existing theme/typography, maintain Liquid Glass and tab ordering, keep photo content primary, preserve legibility and native dismissal, and compare screenshots visually rather than equating an AX pass with visual quality. Audit longer translations (German), RTL Arabic, TR and EN before release. Test status and outcomes must remain intelligible without color.

Performance: collect at least 3 cold/warm runs each on physical iPhone 14, then compare 9/30/100/365-photo sequences and a long background render. Record dataset bytes, output dimensions and codec, elapsed time, peak memory, p95 transition, hangs and thermal state. Use Time Profiler, Allocations, Animation Hitches and Organizer; use sysdiagnose only with consent and do not commit raw logs.

- Treat 100 ms as an input-to-first-visible-feedback target for tabs and buttons, not as a deadline for loading a large library or encoding an entire clip. Record 20 consecutive tap-to-response samples with an Instruments trace or frame-by-frame device video; report cold first use and warm p50/p95 separately. XCTest tap wall time includes driver idling and is not an input-latency measurement.
- In Time Profiler and SwiftUI Instruments, repeat Home → Projects → populated timeline → back → Saved. Check long main-thread image/file work, update frequency, and hitches. In Allocations mark generations before and after 20 repeats, close the last sheet, then distinguish retained images/screens from intentional caches. Repeat with Reduce Motion enabled and under a memory warning.
- For export, record first progress feedback, total encode time, and maximum working set separately. Test an interrupted render with a disposable project, and confirm near-idle CPU after dismiss/cancel. Do not publish a before/after improvement without comparable input, device, build configuration and run counts.

Privacy/integrity: inspect app + extension manifests and permission strings; test denied/day-to-day scope; check original Photos unchanged, independently reopened persistent data and valid output metadata. Validate iCloud with two test Apple accounts and review feedback disclosures in App Store Connect. Never seed production data.
