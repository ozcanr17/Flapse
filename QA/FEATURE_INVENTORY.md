# Feature inventory (source survey)

| Area | Implemented surfaces | Matrix |
|---|---|---|
| Entry and navigation | Onboarding, optional Sign in with Apple, Home activity/streaks, Projects, capture action, Saved, Settings, theme/language | NAV, A11Y |
| Projects | Category/cadence, add/edit, filter/sort, project cards, soft delete/restore, privacy, collaboration invites | PROJECT, PRIV |
| Photos and clips | System PHPicker, existing/new project imports, camera/manual assignment, Vision suggestions, clip mode, dates/location, timeline/search, crop/rotate/flip/retake, batch metadata | PHOTO, CAM |
| Studio | Photo/video render, align/crop, aspect, speed, slow ending, effects/watermark, imported/bundled music, rhythm timeline/manual offsets, progress/cancel/retry, background tasks, Live Activity | RENDER, BG |
| Outputs | Save to app/Photos, share, playback, saved thumbnails, progress cards/before-after/story, folder/single-file project archives | OUT, ARCH |
| Commerce | StoreKit 2 monthly/yearly/lifetime, eligibility-based trial, gating, purchase/restore, legal links | STORE |
| Services | Private iCloud metadata/photos, shared project CloudKit, reminders, home widgets, lock-screen widgets and render Live Activity, feedback, optional location | CLOUD, PRIV, DEVICE |

Architecture: native SwiftUI, SwiftData, AVFoundation, Vision, StoreKit 2, CloudKit, ActivityKit and WidgetKit. No runtime package dependency declared in the Xcode project. iOS 17 deployment target; test iOS 26.5 plus an eligible pre-26 runtime. No custom payment processor, production RevenueCat SDK, or standalone web account in this candidate. Do not test these as if implemented.
