# Flapse — App Store Connect Listing Kit

Working metadata, not a record of App Store Connect settings. See [launch strategy](#launch-strategy) and [localized drafts for all 20 languages](AppStoreLocalizations.md). Recheck the selected build, live products and screenshot set before submitting.

## Launch strategy

### Pricing and markets

- Recommendation: keep the three products and one useful free project. Make yearly the primary Pro offer, monthly the low-commitment option, and lifetime a visible secondary choice. Do not require a trial or a purchase for the first useful export.
- For discussion, start with **US $0.99 / $6.99 / $19.99** and **TR ₺24,99 / ₺199,99 / ₺599,99** (monthly / yearly / lifetime). These are proposed price points, not current prices or promises. The US proposal separates the lifetime unlock from the first year; in Turkey, ₺199,99 gives the yearly plan a discount against 12 × ₺24,99. Check selectable price points and net proceeds in Connect before choosing.
- Keep a 7-day introductory free trial for eligible new subscribers if configured and verified. Prefer one clear message on the paywall: “7 days free, then [localized price]/year” alongside renewal/cancellation terms, Restore Purchases, and the trial-ineligible price state. A subscriber can redeem only one introductory offer per subscription group. Lifetime has no trial. [Apple: introductory offers](https://developer.apple.com/help/app-store-connect/manage-subscriptions/set-up-introductory-offers-for-auto-renewable-subscriptions)
- Set storefront prices in App Store Connect; let StoreKit display the billed currency and localized price. Use Apple’s starting price equivalents for most regions. Override Turkey first, then evaluate Brazil, Mexico, India, Indonesia, Thailand, and Vietnam where a separate local point is justified. Do not key the price to the in-app language. [Apple: storefront pricing](https://developer.apple.com/help/app-store-connect/manage-subscriptions/manage-pricing-for-auto-renewable-subscriptions)
- Prepare EN-US and TR immediately. Next localize whole pages for DE, FR, ES-MX, PT-BR, JA and KO, then pilot Thai, Indonesian, Vietnamese and Hindi. Localize the copy for every supported locale even if graphics roll out in waves. Do not imply that adding a locale automatically opens a storefront or improves rank. Use storefront impressions, product-page → install conversion, first export, trial → paid, renewal, and refunds to decide where to spend. Start with aggregate App Store Connect metrics; do not promise SDK-free privacy after adding new telemetry without a new audit.

### Poster-style screenshots with actual UI

Yes: compose editorial posters **around real screens**. Start with one short headline, an accurate screenshot large enough to read, then a result crop if it helps. Keep the first three legible at search-card scale. Repeat one typography and background system, vary the subject. Use real 6.9-inch and 13-inch captures as appropriate and use the iPad layout rather than stretching an iPhone screenshot. [Apple: screenshot guidance](https://developer.apple.com/help/app-review/guideline-reference/2-3-3-screenshots/) · [Device specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications)

| Card | EN headline | TR headline | Real screen and evidence |
|---|---|---|---|
| 1 | See what changed | Değişimi bir bakışta gör | A plant or room progress timeline with a before/after result. Result first. |
| 2 | Frame the next shot | Sonraki kareyi kadrajla | Actual camera preview with the center crosshair. |
| 3 | Set the pace | Değişimin ritmini seç | Timelapse Studio showing music and rhythm timeline. Mark paid controls as Pro. |
| 4 | In focus, frame by frame | Her karede aynı odak | Smart/manual alignment. A sports example is a strong campaign variant **only after qualification**; show two distances and matched frames, not a fixed ball drawn over the screenshot. |
| 5 | One project, two cameras | Tek proje, iki kamera | Invite and shared timeline, only after the two-account Production test passes. Mark Pro. |
| 6 | Your photos, your iCloud | Fotoğrafların, kendi iCloud’unda | The optional backup switch and its actual explanation. Mark Pro where required. |

- Start with EN/TR posters and keep caption layers separate for localization. For RTL mirror only typography/layout that truly mirrors in-app; don't distort screenshots. Re-capture iPad and localized UI rather than editing button labels onto the image.
- A 15–30 s preview makes motion features tangible: begin with real output playback **in Flapse**, show the project timeline and the rhythm timeline, then play the result. Mark paid features as Pro. Use footage captured in the app, no private reference reel or employer branding. Separate demo data from actual personal accounts.
- After baseline measurement, test Family, Plants/Home and Sports or Creators as different entry pages, not as unrelated tags. Use one marketing variable per test. [Apple: custom product pages](https://developer.apple.com/help/app-store-connect/create-custom-product-pages/configure-multiple-product-page-versions/)

### Claims and App Store search

- Position as **“take or import photos → arrange them in a project → share a progress video.”** The camera has a center crosshair; automatic and manual alignment operate on stills during video creation. The camera does not display the previous photo.
- Optional iCloud backup syncs project records, photo frames and related metadata to the user’s iCloud account. Original video clips and rendered MP4 files remain local unless the user exports them. Shared projects make invited content available to participants via CloudKit. Say what happens; do not say “zero security risk,” or include the sharing claim before production permissions and the two-account flow are verified.
- Say “arrange cuts around detected musical beats,” not that every cut lands exactly on every track. Say “centers recognized balls and keeps their size consistent,” not that tiny, obscured or multiple balls are always tracked. For follow-up build copy, invite users to **Settings → Send Feedback**; verify that destination before marketing it.
- Use local search terms and phrases, no competitor names or redundant app-name terms. Verify exact byte counts in the App Store Connect field; the keyword budget is 100 bytes per locale, not 100 characters for all scripts. [Apple: metadata limits](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information) · [Supported localizations](https://developer.apple.com/help/app-store-connect/reference/app-information/app-store-localizations)

---

## App Name (30 chars max)

- TR/EN: `Flapse — Daily Timelapse`
- Fallback if taken: `Flapse: Photo a Day Video`

## Subtitle (30 chars max)

- EN: `Daily progress videos`
- TR: `Günlük değişim videoları`

## Promotional Text (170 chars, editable without review)

- EN: `Capture or import photos, track change on a project timeline, and turn your frames into a timelapse you can share.`
- TR: `Fotoğraf çek veya içe aktar, değişimi proje zaman çizelgesinde takip et ve karelerini paylaşabileceğin bir timelapse’e dönüştür.`

## Description (4000 chars max)

### English

```
See how a plant grows, a room changes or your training progresses. Take photos with Flapse or import photos you already have. Follow the change on your project timeline and turn it into a video you can share.

CAPTURE AND CREATE
• Use the camera’s center crosshair to frame a subject, or add existing photos from the library.
• Smart Alignment can help line up still frames when you create a video. Results depend on the photos.
• Choose a format such as 9:16, 1:1 or 16:9 and adjust the speed. Add dates or notes to give the video context.
• Set capture reminders and follow your project’s streak.
• Use Flapse in any of 20 in-app languages.

FREE AND PRO
Start with one project and up to 14 frames. Pro removes those limits and adds per-frame manual alignment, music, options to sync photo cuts with detected beats, and higher-resolution video export without the in-frame Flapse mark.

Optional iCloud Backup with Pro syncs project details, photos and related metadata through your iCloud account. Original video clips and rendered timelapses are not backed up by Flapse. You can export video files separately.

Terms of Use: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Privacy Policy: https://ozcanr17.github.io/Flapse/privacy/
```

### Turkish

```
Bir bitkinin büyümesini, evindeki değişimi veya antrenman ilerlemeni fotoğraflarla takip et. Flapse ile fotoğraf çek ya da elindekileri içe aktar. Değişimi zaman çizelgesinde gör ve kareleri paylaşabileceğin bir timelapse’e dönüştür.

ÇEK VE OLUŞTUR
• Kameradaki merkez artısıyla kadrajını ayarla veya arşivinden fotoğraf ekle.
• Akıllı hizalama, video oluştururken fotoğraf karelerini eşleştirmeye yardımcı olur. Sonuç, çekimlere göre değişebilir.
• 9:16, 1:1 veya 16:9 gibi oranlar seç; hızı ayarla, tarih veya not ekle.
• Çekim hatırlatıcıları ayarla ve proje serini takip et.
• Flapse’i Türkçe dahil 20 dilde kullan.

ÜCRETSİZ VE PRO
Bir proje ve en fazla 14 kareyle ücretsiz başla. Pro bu sınırları kaldırır; kare kare manuel hizalama, müzik, fotoğraf geçişlerini algılanan ritme göre ayarlama ve görüntü içindeki Flapse etiketi olmadan daha yüksek çözünürlükte dışa aktarma seçenekleri sunar.

Pro ile isteğe bağlı iCloud Yedekleme, proje bilgilerini, fotoğrafları ve ilgili kayıt bilgilerini iCloud hesabın üzerinden eşitler. Orijinal video klipleri ve üretilen timelapse dosyaları Flapse tarafından yedeklenmez. Video dosyalarını ayrıca dışa aktarabilirsin.

Kullanım Koşulları: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Gizlilik Politikası: https://ozcanr17.github.io/Flapse/privacy/
```

## Keywords (100 bytes, comma-separated)

- Use the current EN/TR keywords from [the locale drafts](AppStoreLocalizations.md).

## Categories & Rating

- Primary: **Photo & Video** · Secondary: Lifestyle
- Complete the current questionnaire, including any content-sharing features that apply. Use the rating assigned by App Store Connect. [Apple: age rating](https://developer.apple.com/help/app-store-connect/manage-app-information/set-an-app-age-rating/)

## In-App Purchases (verify live prices and offers before publishing)

| Reference | Product ID | Type |
|---|---|---|
| Pro Monthly | `com.ridvan.timelapse.pro.monthly` | Auto-renewable, proposed group "Flapse Pro" |
| Pro Yearly | `com.ridvan.timelapse.pro.yearly` | Auto-renewable, proposed same group |
| Pro Lifetime | `com.ridvan.timelapse.pro.lifetime` | Non-consumable |

Localized IAP display names: Pro (Aylık/Monthly), Pro (Yıllık/Yearly), Pro (Ömür Boyu/Lifetime).


## App Privacy (Nutrition Labels)

- **Data collected:** Other User Content (feedback text), Email Address (optional feedback contact), and Other Diagnostic Data (app version, iOS version, device model). Conservatively declare all three as linked to identity because they can coexist in one feedback record and CloudKit assigns the record to a stable user identifier. They are used only for App Functionality and never for tracking. Photos, location tags and Sign in with Apple data stay on device or in the user's private iCloud/CloudKit, which the developer cannot access.
- Tracking: **No** based on the current source. There is no analytics or advertising SDK in the app. Reconfirm the shipped archive and live privacy questionnaire before submitting.

## App Review Notes (paste into the Notes field)

```
Flapse is a daily-photo timelapse app. No account is required: Sign in with Apple is optional (a "Continue without signing in" option is offered). Sign in with Apple and the device's iCloud account are separate; personal iCloud backup is turned on in Settings. It syncs project records and photos, not original video clip or rendered timelapse files. Flapse stores the optional Apple sign-in identifier only in the device Keychain and sends no account record to a developer server. The local sign-in record can be deleted in Settings → Hesap → Hesabı sil.

• The Pro paywall is accessible through Settings. Prices and introductory offers, if available, are supplied by StoreKit. Restore Purchases is available.
• Photo alignment is performed when creating a video, not in the camera preview. Manual alignment and music selection require Pro. Music can be imported from Files.
• Optional Capture Together uses Apple's CloudKit sharing. The owner and invitee need distinct iCloud accounts to test it.
• Subject recognition, transition processing, and supported on-device caption generation operate on-device. Captions have a non-AI fallback when the model or language is unavailable.
```

Before using these notes, verify the CloudKit sharing path and bundled music distribution rights. Do not use an unverified trial or account entitlement as a review instruction.

## What's New (v1.0)

- EN: `Capture or import photo frames and turn them into shareable timelapses. Choose the format, framing and pace in Timelapse Studio.`
- TR: `Fotoğraf çek veya içe aktar ve kareleri paylaşılabilir timelapse videolarına dönüştür. Oranı, kadrajı ve hızı Timelapse Stüdyosu’nda ayarla.`

## Pre-submission checklist

- [ ] CloudKit schema deployed to Production
- [ ] Paid Apps agreement Active; bank + tax complete (IAP'ler bu olmadan oluşturulamaz)
- [ ] Small Business Program (başvuruldu, onay bekliyor — yayını BLOKLAMAZ; onaylanınca komisyon %15'e düşer)
- [ ] Confirm the three live IAP products, storefront prices, any introductory offers, and matching review evidence
- [ ] Terms & Privacy URLs live (update the URLs above to your real pages before submitting)
- [ ] Confirm that the selected Turkish and English screenshots match the submitted build; [exclude archived assets](../AppStoreScreenshots/README.md)
- [ ] TR + EN metadata entered in App Store Connect
- [ ] TestFlight pass on a real device: capture, Akışkan export, imported-song beat sync, per-photo alignment, Capture Together across two devices, widgets
