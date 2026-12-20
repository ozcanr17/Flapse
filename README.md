# Flapse

> Capture the same subject one frame at a time and watch change unfold as a shareable timelapse video.

Flapse is a native iOS app for building day-by-day "progress" timelapses — a beard, a child, a person, a plant, a fitness journey, a pregnancy, a daily outfit. You take one aligned photo per day (or on your own cadence), the app keeps you on streak, and turns your frames into a polished, music-backed video.

- **Platform:** iOS 17.0+ (iPhone & iPad) · widget extension + Live Activity included
- **Stack:** Swift, SwiftUI, SwiftData, CloudKit, StoreKit 2, AVFoundation, Vision, Core ML, WidgetKit, ActivityKit, and Apple Foundation Models. Ball Sports uses an [on-device Core ML model](Flapse/Features/Export/YOLOv3Tiny-NOTICE.txt), without a third-party runtime SDK.
- **Languages:** 20, switchable in-app without restarting. See the [list of store locales](docs/AppStoreLocalizations.md).
- **Bundle ID:** `rozcan.Flapse` · **Version:** 1.0 (1)

---

## App Tour

For contributors: open the repository root and read [AGENTS.md](AGENTS.md). [PROJECT.md](PROJECT.md) points to the shortest relevant checks; [DESIGN.md](DESIGN.md) records UI conventions. Use only the applicable installed skill and keep one canonical set of instructions and release notes.

### Welcome & first launch
A restrained onboarding screen introduces the core loop — smart alignment, cadence reminders, one-tap timelapse — with a privacy note ("your photos stay on your device"). The app opens in the phone's system language automatically, and ProMotion displays run the full 120 Hz.

### Navigation — floating liquid glass tab bar
Four tabs (Home, Projects, Saved, Settings) plus a center capture button live in a custom **liquid glass** bar: a restrained neutral capsule follows the selected tab, you can drag along the bar to scrub tabs, and re-selecting Projects always pops back to the list. The content uses native `TabView` lifecycle management so heavy screens do not animate together during every switch.

### Home — daily dashboard
- **Time-aware greeting** (good morning / afternoon / evening / night) with today's date.
- **Activity hero card** — a GitHub-style contribution grid where every square is that day's actual photo, plus total frame count and today's to-do state.
- **"Time to shoot today"** — quick rows for every project whose capture is due.
- **Daily focus card** — the next due project and its latest frame lead directly into capture.
- **Compact stats** — a calm 2×2 grid for active projects, total frames, longest streak, and this week, followed by one rotating capture tip.
- **Recent frames** — horizontally scrolling strip of the latest photos.

### Projects
Each project is a full-bleed photo card showing its latest frame, title, frame count, and cadence. The list is ordered by latest capture activity. Projects with an active day streak get a slowly moving, glow-free orange border and streak badge. In-progress and finished (unsaved) timelapse renders appear at the top of the same list; an unsaved render stays until you open and check it. Toolbar: *create project from Photos* (bulk import) and *new project*.

Sign in with Apple is optional: people can create a project without a Flapse sign-in. iCloud features use the device’s iCloud account separately.

**Categories:** Me, Person, Child, Plant, Hair & Beard, Pet, Fitness, Pregnancy, Baby, Outfit, Home & Décor, Ball Sports, Couple Mode (Pro), Video, and Other.

In Ball Sports photo projects, Smart Alignment centers a recognized ball and targets a consistent diameter. For frames that need manual correction, center the ball and fit the adjustable circle to its edge. This affects video framing, not the saved originals. Uncertain frames retain their normal framing.

### Camera
The capture screen has a fixed center crosshair for framing. Automatic photo alignment runs in Timelapse Studio during video generation. In Couple Mode, the export can mirror a confidently swapped pair before group alignment. Optional location tags and capture milestones are supported.

**Auto-sorting (Pro):** shoot from the tab bar without picking a project. After the shutter you first **review the photo** (use / retake / cancel). Vision then suggests a project — face-crop signatures learn from previous photos using the top three nearest matches — and **always asks for confirmation** with the photo attached: accept the suggestion, or pick/create another project.

### Project detail
A hero image, stats (total frames, day streak, days running), collaborator names for shared projects, and a timeline of every frame with month filters. Opened photos support **pinch-to-zoom, pan, double-tap zoom, crop, horizontal/vertical flip, and 90-degree rotation**. Toolbar: **share** (choose *Streak Card*, *Before & After card*, or a **9:16 Story Card** sized for Reels/TikTok — Day 1 on top, today below, day-count badge in the middle), **edit project**, **add photos** (bulk import with EXIF date ordering), and **Capture Together invite**.

Free tier: 1 project, 14 frames; lapsed subscribers keep their newest project with the latest 14 frames visible, the rest locked behind the paywall.

### Timelapse Studio (export)
Tap *Create Timelapse* and the studio opens with a live preview that resizes to your chosen aspect ratio:

| Control | Options |
|---|---|
| **Speed** | slider 0.25×–3× |
| **Zoom** | slider 0.5×–2×, scaled around center |
| **Aspect** | 3:4 · 9:16 · 9:18 · 1:1 · 4:3 · 16:9 |
| **Music (Pro)** | off · built-in tracks · import a supported audio file from Files |
| **Beat sync (Pro)** | arrange photo cuts around detected beats and refine the timing in the rhythm timeline |
| **Transition** | cut · smooth eased crossfade · **Fluid (AI, Pro)** — Vision optical-flow morphing that warps faces and scenes between frames |
| **Alignment** | **Smart is on by default for everyone** (eye-locked face tracking, torso pose for fitness/outfit, belly for pregnancy, group for couples, saliency fallback) · off · **Manual per-photo (Pro)** — page through every frame, drag / pinch-zoom / two-finger-rotate each one, or Apply to All |
| **Overlays** | date stamp, custom note, corner positions; free tier carries the FLAPSE mark |

Framing can use a soft edge extension. Exports can end with a short Flapse outro with the journey length and a QR code linking to the app site.

**Render progress:** the Studio shows progress inline. You can leave the Studio and reopen a render from Projects. Optional long-background rendering depends on system support and settings.

After rendering: share, save to Photos, **save in-app to the Saved library**, and (on Apple Intelligence devices) an **on-device AI caption** ready to copy.

### Saved — in-app video library
Finished timelapses can be stored inside the app: a poster grid with durations, full-screen playback (AVPlayerViewController with native fullscreen), share / save-to-Photos / delete via context menu. In-progress renders and ready-but-unsaved videos are listed at the top so nothing gets lost.

### Capture Together (Pro)
Capture Together uses CloudKit to let invited participants contribute photo frames to a shared project. Production permissions and the two-account flow must be reverified on the release build before promoting the feature.

### Recently Deleted
Deleted projects and individual photos rest in a Settings trash for 30 days; deleted saved timelapses for **7 days** — all with per-item restore or immediate permanent deletion.

### Hidden items
Projects and saved timelapses can be hidden from their context menus. Hidden content is removed from Home, Projects, Saved, widgets, reminders and quick capture, and is available under Settings only after Face ID, Touch ID or the device passcode succeeds. The vault locks again whenever Flapse leaves the foreground.

### Settings
Membership (paywall/restore) · Account (Sign in with Apple) · feature toggles (smart alignment default, iCloud backup) · **iCloud Status panel** (sign-in, iCloud account, backup, cloud-vs-local store) · Theme gallery · **App language picker** (globe icon, instant switch) · Recently Deleted · reminders with hour picker · stats · welcome replay · camera permissions.

### Notifications & reminders
Daily reminders arrive **with yesterday's photo attached** and a day-numbered title ("Day 41 — keep going"), scheduled per project cadence at your chosen hour.

### Widgets
1. **Today** — small and medium home-screen layouts for the current streak, capture status, and latest project photo
2. **Activity** — small, medium, and large photo calendars covering the last 5 weeks
3. **Projects** — medium and large editorial grids using the latest project covers
4. **Lock Screen** — inline (4×1), rectangular (2×1), and circular (1×1) layouts for streak and capture status

The widgets use adaptive system surfaces, restrained accents, and the user's photos as the visual focus. **Tapping any widget deep-links straight into the camera** for today's due project (`flapse://capture`).

### Monetization
Freemium. **Flapse Pro** — monthly ($0.49), yearly ($4.99, best value), both with a **7-day free trial**, or lifetime ($9.99) — unlocks unlimited projects/frames, manual per-photo alignment, fluid AI transitions, music & beat sync, Capture Together, iCloud backup, auto-sorting, unlimited import, and high-resolution export with an optional in-frame watermark. Smart alignment is free for everyone. Prices come from App Store Connect (Turkey overrides: 24,99₺ / 249,99₺ / 499,99₺).

---

## Development

Open `Flapse.xcodeproj` (Xcode 16+), scheme **Timelapse**. StoreKit testing is preconfigured via `Products.storekit`.

```sh
xcodebuild -project Flapse.xcodeproj -scheme Flapse \
  -destination 'platform=iOS Simulator,name=iPhone 17' test
```

Architecture: MVVM with protocol-based services (`ProjectRepository`, `StoreService`, `CameraService`, `SharedProjectService`, `TimelapseComposer`); tests inject fakes/in-memory stores; UI tests launch with `--uitests -auth.appleUserID …` for clean state. Rendering-quality changes are guarded by **pixel-level tests** that decode real exported videos.

Before shipping builds with sharing/backup: deploy the CloudKit schema to Production in the [CloudKit Console](https://icloud.developer.apple.com). App Store listing copy lives in [`docs/AppStoreListing.md`](docs/AppStoreListing.md). Privacy & support pages live in [`docs/`](docs/) (GitHub Pages).

Sign in with Apple does not enable iCloud backup or sign the device into iCloud. CloudKit sync requires the same iCloud account to be active in the Settings app on each device. When enabled in Flapse Settings, the Pro backup preference is mirrored through iCloud key-value storage. Restart Flapse to open the CloudKit-backed store. This syncs project records, photos, and capture metadata; original video clips and saved timelapse files are not synced by Flapse.

## Privacy

Photos stay on device unless the user enables iCloud backup or Capture Together (both Apple iCloud, user's own account). No analytics, no tracking, no third-party SDKs. AI captions and subject recognition run entirely on-device.
