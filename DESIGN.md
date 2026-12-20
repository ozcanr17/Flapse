# Flapse design conventions

- Preserve the native SwiftUI navigation and existing Liquid Glass controls. Reuse theme and contrast roles in `Flapse/Theme.swift`; use light lettering on saturated fills where contrast permits.
- Keep the capture reticle fixed and the camera portrait-only. In alignment, derive the selected location from the same fitted image layout used to draw the preview.
- Keep status/controls below system safe areas. Prefer inline progress and cancellation; do not surface a foreground banner for a timelapse already visible in the app.
- Check a notched iPhone and a Dynamic Island device when changing sheet placement. Verify long localized labels, larger type, VoiceOver labels, and touch targets.
