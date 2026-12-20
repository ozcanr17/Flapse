# Flapse — Nihai App Store Yayınlama Yönergesi

**19 Aralık 2026 yayın kapısı — henüz gönderme.** Üst sistem kartı, iCloud kapsamı ve Ana Sayfa Pro kilidi düzeltildikten sonra yeniden imzasız arşiv alındı. Aşağıdaki Ağustos 2026 imzalı IPA bu kaynakları içermiyor. Son kanıtlar [QA yayın denetiminde](QA/APP_STORE_READINESS.md). Gizlilik ve destek sayfalarını GitHub Pages'da güncelle, `bash scripts/release_preflight.sh --require-live-policy` çalıştır ve bu adayın imzalı TestFlight sürümüyle fiziksel iPhone 14, Sandbox ve CloudKit Production kontrollerini tamamla.

Son güncelleme: **15 Ağustos 2026**

Hedef sürüm: **Flapse 1.0 (1)**

Bundle ID: `rozcan.Flapse` · Widget: `rozcan.Flapse.Widgets`

Arşivlenmiş Ağustos 2026 kararı: **O tarihteki kaynak yayın adayıydı.** Bugünkü gönderim kararı için üstteki tarihli QA denetimini kullan.

Bu dosya Flapse için tek kanonik yayın yönergesidir. `APP_STORE_YAYIN_DURUMU.md`,
`RELEASE_CHECKLIST.md`, `RELEASE_AUDIT_REPORT.md` ve `REVENUECAT_KURULUM_REHBERI.md`
ayrıntılı kanıt/alt kontrol listeleridir; bir çelişki olursa bu dosyanın en güncel hâli
esas alınır.

Durum işaretleri:

- ✅ Projede doğrulandı veya otomatik test edildi.
- 🟡 Hesap sahibi/App Store Connect/gerçek cihaz işlemi gerekiyor.
- ⛔ Tamamlanmadan gönderilmemeli.

Apple kaynakları:

- Gönderim gereksinimleri: https://developer.apple.com/app-store/submitting/
- App Review Guidelines: https://developer.apple.com/app-store/review/guidelines/
- App Privacy: https://developer.apple.com/app-store/app-privacy-details/
- Screenshot ölçüleri: https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications
- Hesap silme: https://developer.apple.com/support/offering-account-deletion-in-your-app/

---

## 1. Doğrulanmış yayın adayı

### Derleme, imza ve test

- ✅ Xcode 26.6 / iOS 26 SDK ile Release build başarılı.
- ✅ Swift 6 complete strict concurrency etkin.
- ✅ Release'te Swift ve C/Objective-C uyarıları hata kabul ediliyor.
- ✅ Static analyzer başarılı.
- ✅ 203 uygun unit test geçti; 0 hata.
- ✅ Ana ekran erişilebilirlik ve en büyük Dynamic Type UI testleri geçti.
- ✅ 13 inç iPad kullanıcı yolculuğu UI testi geçti.
- ✅ Generic iOS archive ve App Store Connect IPA export başarılı.
- ✅ Son denetim IPA'sı `build/export-20260811-audit/Flapse.ipa`.
- ✅ Apple Distribution imzası; `get-task-allow=false`.
- ✅ Push ve CloudKit ortamı export edilen IPA'da Production.
- ✅ Release binary içinde Debug Pro anahtarı, UI-test veri deposu veya performans
  trace yolu bulunmuyor.
- ✅ Minimum iOS 17; Apple'ın 28 Nisan 2026'dan itibaren istediği iOS 26 SDK ile
  yükleme şartı karşılanıyor.

İlk build yüklenmeden hemen önce aynı commit'ten yeniden Archive alınmalıdır; eski audit
IPA'sı yalnız teknik kanıttır. Organizer'da yüklenen binary'nin sürümü **1.0 (1)** olmalıdır.

### Mimari ve performans

- ✅ Liste ve grid'ler lazy yükleniyor.
- ✅ Proje detayı önce ilk 10 kareyi açıyor; devamı kullanıcı isteğiyle yükleniyor.
- ✅ Liste hücrelerinde tam çözünürlüklü görsel decode edilmiyor; thumbnail downsampling var.
- ✅ Thumbnail cache sınırlı ve memory warning'de temizleniyor.
- ✅ Büyük export/görsel analiz işlemleri UI thread'i dışında çalışıyor.
- ✅ Kamera kılavuzu, günlük çekimde aynı özne noktasını hedeflemek için merkez `+`
  referansına indirildi.
- ✅ Manuel “Tümüne Uygula”; aynı koordinatı kopyalamak yerine Vision hayvan/insan/yüz
  landmark'ı, neural region feature print ve güvenli sahne kaydı sırasıyla çalışıyor.
  Güveni düşük kare uydurma bir dönüşümle bozulmuyor.
- ✅ iOS 26 `BGContinuedProcessingTaskRequest` wildcard tanımı
  `rozcan.Flapse.timelapse.*` Info.plist'te mevcut.
- ✅ Live Activity/Dynamic Island ve klasik background fallback kodu mevcut.
- 🟡 Gerçek cihazda 300–500+ kareli proje ile son Instruments ölçümü yine yapılmalı.

### Güvenlik

- ✅ Kaynakta API secret, private key, token veya özel backend credential bulunmuyor.
- ✅ Sign in with Apple kimliği/e-posta/ad yalnız Keychain'de saklanıyor.
- ✅ Kullanıcı Apple ayarlarından Flapse yetkisini kaldırdığında credential state ve
  revocation notification ile yerel oturum temizleniyor.
- ✅ Pro erişimi Release'te yalnız doğrulanmış StoreKit 2 transaction'larından geliyor.
- ✅ `.flapseproject` import'u traversal, symlink, boyut ve kayıt sayısı kontrollerine sahip.
- ✅ Import var olan projeyi değiştirmiyor; yeni kimliklerle ayrı proje yaratıyor.

---

## 2. Metadata ve ürün sayfası

### App Store Connect uygulama kaydı

- 🟡 App Store Connect → My Apps → New App:
  - Platform: iOS
  - Name: **Flapse**
  - Primary language: Turkish
  - Bundle ID: `rozcan.Flapse`
  - SKU: `flapse-ios`
  - Primary category: **Photo & Video**
  - Secondary category: **Lifestyle** (isteğe bağlı)
- 🟡 Uygulama adı, alt başlık, açıklama, promotional text ve keywords alanlarını
  `docs/AppStoreListing.md` içinden gir.
- ✅ Uygulama içi marka adı Flapse; “timelapse” yalnız içerik/işlem türü olarak kullanılıyor.
- ✅ Listing metnindeki yanlış “Sign in with Apple projeleri iCloud'a bağlar” iddiası
  kaldırıldı. Eşitleme cihazın iCloud hesabına bağlıdır.
- 🟡 App Store Connect'teki fiyat, özellik ve trial ifadelerinin gerçek ürün ayarlarıyla
  birebir aynı olduğunu son kez karşılaştır.
- 🟡 Güncel yaş derecelendirme anketini dürüstçe yanıtla. Flapse'ın kendi içeriği
  uygunsuz içerik sunmaz; kullanıcı fotoğrafları private/off-store kalır.

### URL'ler

- ✅ Privacy Policy: https://ozcanr17.github.io/Flapse/privacy/
- ✅ Support: https://ozcanr17.github.io/Flapse/support/
- ✅ Her iki URL 13 Ağustos 2026'da HTTP 200 ve HTTPS olarak doğrulandı.
- 🟡 App Store Connect'e repo klasörü URL'si değil yukarıdaki canlı sayfaları gir.

### Ekran görüntüleri

- iPhone aday seti: `AppStoreScreenshots/6.9-inch/tr/`
  - 5 PNG, her biri 1320 × 2868, alfa yok.
- iPad aday seti: `AppStoreScreenshots/13-inch/tr/`
  - 3 PNG, her biri 2064 × 2752, alfa yok.
- 🟡 Seçilen build ile aynı arayüzü gösterdiklerini kontrol et ve güncel [Apple ölçü tablosunu](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications) esas al.
- 🟡 Eski Pro ekranları arşivdedir: yükleme. Güncel ücret ve teklif doğrulanırsa yeni ekran al.
- 🟡 İngilizce mağaza lokalizasyonu açılacaksa İngilizce ekran görüntüsü seti de önerilir;
  yoksa Apple uygun fallback görsellerini kullanabilir.
- 🟡 İstenirse gerçek kameradaki merkez artısını gösteren bir kare ekle; kamera görseli zorunlu değildir.
- 🟡 Ekran görüntülerinde gerçek kişi, gerçek e-posta, ev adresi veya özel konum kullanma.

Önerilen iPhone sırası:

1. `01-Ana-Sayfa.png`
2. `02-Projeler.png`
3. `03-Proje-Detayi.png`
4. `04-Timelapse-Studyo.png`
5. `05-Kaydedilenler.png`

---

## 3. Gizlilik, izinler ve ATT

### Info.plist izin açıklamaları

Altı izin açıklaması projede mevcut ve 20 dilde boş/needs-review çeviri yok:

- ✅ `NSCameraUsageDescription`: ilerleme fotoğrafı çekimi.
- ✅ `NSMicrophoneUsageDescription`: video modunda ses kaydı.
- ✅ `NSPhotoLibraryUsageDescription`: seçilen görseller ile tarih/konum metadata'sını içe aktarma.
- ✅ `NSPhotoLibraryAddUsageDescription`: kare ve timelapse çıktısını Fotoğraflar'a kaydetme.
- ✅ `NSLocationWhenInUseUsageDescription`: kullanıcı isterse çekime yer etiketi ekleme.
- ✅ `NSFaceIDUsageDescription`: gizlenen proje/timelapse ve korunan alanları açma.
- ✅ İzinler ilgili özellik kullanıldığında isteniyor; reddetme akışları mevcut.
- ✅ Fotoğraf içe aktarma sistem PhotosPicker ile kullanıcının seçtiği öğeler üzerinden çalışıyor.

### Privacy manifest ve App Privacy formu

- ✅ Ana uygulama ve widget içinde geçerli `PrivacyInfo.xcprivacy` var.
- ✅ Tracking: `false`; tracking domain yok.
- ✅ Required Reason API: UserDefaults `CA92.1` ve `1C8F.1`.
- ✅ Mevcut 1.0 binary'sinde üçüncü taraf runtime SDK/analytics/reklam SDK'sı yok.
- ✅ ATT framework/IDFA kullanılmıyor; `NSUserTrackingUsageDescription` eklenmemeli ve
  ATT popup gösterilmemeli.

⛔ App Store Connect → App Privacy alanında “Data Not Collected” seçme. Feedback akışı
developer-readable public CloudKit'e veri gönderir. Şunları gir:

| Veri türü | Linked | Tracking | Amaç |
| --- | --- | --- | --- |
| Email Address | Evet | Hayır | App Functionality |
| Other User Content | Evet | Hayır | App Functionality |
| Other Diagnostic Data | Evet | Hayır | App Functionality |

Feedback'teki tanılama verisi uygulama sürümü, iOS sürümü ve cihaz modelidir. Eşitleme açılırsa fotoğraflar, proje kayıtları ve konum etiketleri kullanıcının kişisel iCloud alanına gidebilir; geliştirici tarafından okunmaz. Flapse orijinal klip veya oluşturulan timelapse dosyalarını iCloud'a eşitlemez.

### RevenueCat sonrası

- ✅ 1.0 StoreKit 2 satın alma katmanı RevenueCat için değiştirilmedi.
- 🟡 Yayın sonrası yalnız raporlama için önce App Store Server Notifications V2 ile
  kodsuz RevenueCat bağlantısı kur. Ayrıntı: `REVENUECAT_KURULUM_REHBERI.md`.
- ⛔ RevenueCat etkinleşince App Privacy'ye **Purchase History** ekle:
  Analytics + App Functionality, Tracking: Hayır.
- ⛔ RevenueCat secret key (`sk_...`) veya Apple `.p8` anahtarı uygulamaya/GitHub'a koyma.
- 🟡 SDK/paywall/entitlement geçişini gerekiyorsa 1.1'de ayrı regresyon testiyle yap.

---

## 4. Sign in with Apple, hesap ve iCloud

- ✅ Sign in with Apple isteğe bağlı; kullanıcı “Giriş yapmadan devam et” ile temel akışı kullanabilir.
- ✅ Sign in with Apple ile cihazın iCloud hesabının ayrı olduğu UI ve metadata'da açıklanıyor.
- ✅ Flapse'ın geliştirici sunucusunda kullanıcı hesabı yok; Apple'ın verdiği kimlik yalnız
  cihaz Keychain'inde tutuluyor ve projelerle/backend kaydıyla eşleştirilmiyor.
- ✅ Ayarlar → Hesap → Hesabı sil, uygulamanın sahip olduğu yerel giriş kimliği/e-posta/ad
  kaydını tamamen kaldırıyor; projeler ayrı private local/iCloud içeriği olarak kalıyor.
- ✅ Apple tarafında yetki kaldırılırsa uygulama eski oturum kaydını otomatik temizliyor.
- 🟡 Review Notes'ta yukarıdaki ayrımı açıkça yaz; “Flapse hesabı iCloud'u senkronlar” deme.
- 🟡 İleride Sign in with Apple kimliği sunucu hesabına bağlanırsa Apple REST API ile token
  revocation ve ilişkili verinin silinmesi zorunlu olur. Mevcut 1.0'da böyle bir sunucu hesabı yoktur.

### CloudKit — gönderim engeli

- ⛔ CloudKit Console'da `iCloud.rozcan.Flapse` Development şemasını Production'a deploy et.
- ⛔ Production ortamında proje, entry, share ve `Feedback` record/field/index'lerini doğrula.
- ⛔ İki farklı gerçek Apple hesabıyla şu testi tamamla:
  1. Hesap A proje oluşturur ve davet linki üretir.
  2. Hesap B linki kabul eder.
  3. Her iki hesap kare ekler.
  4. Değişiklikler iki cihazda görünür.
  5. Silme/restore ve yeniden açılış sonrası duplicate kayıt oluşmaz.
- 🟡 Production container verilerini inceleme sırasında sıfırlama.

---

## 5. İş modeli, IAP ve abonelik

### App Store Connect hazırlığı

- ⛔ Business → Paid Applications Agreement aktif olmalı.
- ⛔ Vergi formları ve banka hesabı tamamlanmış/clear olmalı.
- ⛔ “Flapse Pro” subscription group oluştur.
- ⛔ Product ID'leri kodla birebir aynı gir:
  - `com.ridvan.timelapse.pro.monthly` — Auto-Renewable, 1 month
  - `com.ridvan.timelapse.pro.yearly` — Auto-Renewable, 1 year
  - `com.ridvan.timelapse.pro.lifetime` — Non-Consumable
- ⛔ Aylık ve yıllığa isteniyorsa 1 haftalık Free Trial tanımla. Uygulama trial metnini
  yalnız StoreKit kullanıcının uygun olduğunu bildirdiğinde gösterir.
- ⛔ Her ürüne Türkçe ve İngilizce display name/description, fiyat ve review screenshot ekle.
- ⛔ İlk gönderimde üç IAP'yi de Flapse 1.0 submission'ına bağla.

### Kodda doğrulananlar

- ✅ StoreKit 2 product yükleme ve kriptografik transaction verification var.
- ✅ Pro durumu `Transaction.currentEntitlements` üzerinden türetiliyor.
- ✅ Refund/revocation kontrolü var.
- ✅ `Transaction.updates` uygulama açıkken renewal/refund/Ask to Buy olaylarını dinliyor.
- ✅ Paywall'da StoreKit'ten gelen yerel fiyatlar gösteriliyor.
- ✅ Trial uygunluğu StoreKit'ten sorgulanıyor.
- ✅ Lifetime ürün için yinelenen ücret olmadığı açıklanıyor.
- ✅ Paywall ve Ayarlar'da **Satın alımları geri yükle** bulunuyor; `AppStore.sync()` çağrılıyor.
- ✅ Kullanım Koşulları ve Gizlilik Politikası paywall'dan erişilebilir.
- ✅ Dijital Pro özellikleri için StoreKit dışı ödeme/link/lisans anahtarı yok.

### Sandbox/TestFlight kabul testi

- ⛔ Temiz sandbox kullanıcıyla aylık satın alma.
- ⛔ Yıllık satın alma ve trial uygunluğu.
- ⛔ Lifetime satın alma.
- ⛔ Cancel/pending senaryosu.
- ⛔ Restore: uygulamayı sil-yükle, aynı sandbox Apple hesabıyla geri yükle.
- ⛔ Abonelik expiration/refund sonrası Pro'nun kapanması.
- ⛔ Fiyatlar yüklenmezken retry ve hata UI'ı.

---

## 6. İçerik ve fikrî mülkiyet

- ⛔ Sekiz gömülü soundtrack için ticari App Store dağıtımı ve kullanıcı videosuna
  senkronize/gömme hakkını kanıtlayan lisans/fatura sakla:
  `calm`, `cinematic`, `dreamy`, `joyful`, `minimal`, `sad`, `upbeat`, `warm`.
- ⛔ Haklarından emin olmadığın parçayı ilk sürümden çıkar; varsayım yapma.
- 🟡 Atıf gerekiyorsa uygulama içi yasal/lisans ekranında göster.
- ✅ App Store screenshot demo görseli nötr ve üretim asset'ine dahil değil.
- 🟡 Marka, ikon ve screenshot içerik haklarını sakla.
- ⛔ Apple Music/iTunes preview içeriğini fon müziği olarak paketleme.

---

## 7. Gerçek cihaz TestFlight matrisi

⛔ App Review'e göndermeden önce yüklenen aynı build'i Internal TestFlight'ta test et:

### Temel akış

- [ ] Temiz kurulum → onboarding → Başla → ana ekran.
- [ ] Giriş yapmadan proje oluşturma.
- [ ] Sign in with Apple giriş/çıkış/yerel hesap silme.
- [ ] Kamera fotoğraf ve video; ön/arka kamera; flash ve zoom.
- [ ] Galeriden tek/çoklu içe aktarma; sınırlı Photos erişimi.
- [ ] Tarih, saat ve konum düzenleme; timeline sırası.
- [ ] Crop/free crop/oranlar/flip/rotate ve thumbnail yenileme.
- [ ] Gizlenenler ve Son Silinenler: Face ID başarısızlığı + cihaz şifresi fallback.
- [ ] Proje folder export ve `.flapseproject` tek dosya export.
- [ ] Başka cihaz/hesapta import; fotoğraf, video, tarih, konum ve anchor doğrulama.

### Render ve medya

- [ ] 300–500+ kareli projede timelapse oluşturma.
- [ ] Akıllı hizalama: insan, hayvan ve Mekân & Dekorasyon sahnesi.
- [ ] Manuel hizalama → Tümüne Uygula: kedi burnu/gözü, insan yüzü veya eklemi,
  bitki/genel nesne ve belirgin biçimde ilişkisiz kare senaryoları.
- [ ] Manuel hizalama ve farklı en-boy oranları.
- [ ] Sekiz hazır müzik + Dosyalar'dan kullanıcı müziği.
- [ ] Beat sync, başlangıç kırpma ve audio fade-in/fade-out.
- [ ] Arka plana al/kilitle/aç; Live Activity/Dynamic Island ilerlemesi.
- [ ] Bitmiş videoyu kaydet, paylaş ve yeniden oynat.

### Dayanıklılık

- [ ] Uçak modu, yavaş iCloud, servis hatası.
- [ ] Kamera/Fotoğraflar/konum/mikrofon/bildirim izinlerini reddetme.
- [ ] Düşük depolama alanı.
- [ ] Hızlı sekme ve art arda navigation.
- [ ] Uygulamayı 10 kez background/foreground yapma.
- [ ] En küçük desteklenen iPhone, güncel Pro Max ve 13" iPad.
- [ ] Açık/koyu temalar, Türkçe/İngilizce/Arapça RTL.
- [ ] VoiceOver, en büyük Dynamic Type, Reduce Motion, Reduce Transparency.

### Instruments

- [ ] Time Profiler: launch, tab değişimi, proje açılışı; main-thread >100 ms blokları incele.
- [ ] Core Animation: hitch/FPS; özellikle Liquid Glass bar ve thumbnail grid.
- [ ] Allocations + Leaks: proje/kamera/player ekranını 10 kez aç/kapat.
- [ ] Memory Graph: timer, observer, AVPlayer ve task sahipleri ekran kapanınca bırakılıyor mu?
- [ ] Organizer/TestFlight: crash ve hang raporu var mı?

Bir crash, tekrarlanabilir donma, sonsuz loading veya veri kaybı görülürse gönderimi durdur.

---

## 8. App Review Information

### Reviewer iletişimi

- 🟡 Contact name, telefon ve e-posta güncel olmalı.
- 🟡 Flapse giriş zorunlu olmadığı için özel kullanıcı adı/parola gerekmez.
- 🟡 Özel donanım yerine gerçek kamera gereken akışın simülatörde sınırlı olduğunu belirt.
- 🟡 Backend/CloudKit/GitHub Pages review boyunca açık kalmalı.
- 🟡 IAP'lerin nereden açıldığını ve Birlikte Çekim'in iki iCloud hesabı istediğini yaz.

### Notes alanına yapıştırılacak nihai İngilizce metin

```text
Flapse is a photo-progression and timelapse creation app. An account is not required. The reviewer can choose “Continue without signing in” and use the core project, capture, import, editing, and export flows.

Sign in with Apple is optional and separate from the device's iCloud account. Flapse stores the optional Apple sign-in identifier only in the device Keychain; no account record is sent to a developer server. The local sign-in record can be removed under Settings > Account > Delete Account. Personal iCloud backup is enabled separately in Settings. It syncs project records, photos and capture metadata, not original video clip files or rendered timelapse videos.

To create a project: open Projects, tap +, choose a category, then capture or import photos. To create a timelapse: open the project and tap “Create Timelapse.” Camera testing requires a physical device.

Pro products are available under Settings > Flapse Pro. The paywall contains monthly, yearly, and lifetime products, a Restore Purchases button, Terms of Use, and Privacy Policy. Product identifiers are:
- com.ridvan.timelapse.pro.monthly
- com.ridvan.timelapse.pro.yearly
- com.ridvan.timelapse.pro.lifetime

Capture Together uses private CloudKit sharing. Open a project and tap the people icon to create an invitation. Testing the complete collaboration flow requires a second device signed into a different iCloud account.

Hidden Projects, Hidden Timelapses, and Recently Deleted are protected with Face ID or the device passcode.

Long timelapse exports may start a Live Activity / Dynamic Island activity. iOS 26 Continued Processing is requested only after the user starts a render. On earlier systems the app uses the available background execution time and resumes a background-expired render when the app becomes active.

Photo, camera, microphone, location, notification, and Face ID permissions are requested only when their related features are used. AI/vision features run on device using Apple frameworks. Photos and projects are not sent to the developer.
```

Reviewer için sandbox hesabı sağlanacaksa Notes sonuna ekle; gerçek kişisel Apple hesabını paylaşma.

---

## 9. Archive, Validate, Upload ve Submit

1. 🟡 `main` temiz ve CI yeşil olmalı.
2. 🟡 İlk sürüm için `MARKETING_VERSION=1.0`, `CURRENT_PROJECT_VERSION=1` doğrula.
3. 🟡 Xcode hedefi **Any iOS Device (arm64)** seç.
4. 🟡 Product → Archive.
5. ⛔ Organizer → Validate App; tüm hata/uyarıları değerlendir.
6. 🟡 Distribute App → App Store Connect → Upload.
7. 🟡 Build işlenince Internal TestFlight grubuna ekle ve Bölüm 7'yi tamamla.
8. 🟡 App Store Connect sürüm sayfasında build'i seç.
9. ⛔ Üç IAP'yi aynı submission'a ekle.
10. ⛔ Metadata, privacy, age rating, export compliance, screenshot ve review info
    alanlarında eksik uyarı kalmamalı.
11. 🟡 Add for Review → Submit to App Review.
12. 🟡 İlk sürüm için **Manually release this version** önerilir.

Apple review sırasında soru sorarsa Resolution Center'da kısa, teknik ve ekran yolunu
belirten yanıt ver. Aynı ret sebebini düzeltmeden tekrar göndermek review süresini uzatır.
Expedited Review yalnız gerçek zaman-kritik durumlarda kullanılmalıdır.

---

## 10. Gönderme kararı — zorunlu kapılar

Aşağıdaki altı kutu dolmadan **Submit for Review yapma**:

- [ ] CloudKit Production şeması deploy edildi ve iki hesap paylaşım testi geçti.
- [ ] Paid Apps Agreement, banka ve vergi durumu tamamlandı.
- [ ] Üç IAP eksiksiz ve Sandbox/TestFlight satın alma + restore testi geçti.
- [ ] App Privacy formu üç feedback veri türüyle doğru dolduruldu.
- [ ] Sekiz soundtrack'in ticari kullanım hakları doğrulandı.
- [ ] Yüklenen build gerçek cihaz TestFlight regresyonundan crash/hang/veri kaybı olmadan geçti.

Bu kapılar tamamlandığında Flapse 1.0 için karar: **SUBMIT TO APP REVIEW**.

---

## 11. Yayın sonrası

- Xcode Organizer, App Store Connect Analytics, crash ve hang raporlarını izle.
- RevenueCat'i önce `REVENUECAT_KURULUM_REHBERI.md` içindeki kodsuz server-notification
  yöntemiyle bağla; App Privacy'yi aynı anda güncelle.
- Bir sonraki yüklemede build numarasını artır; özellik sürümünde 1.1'e geç.
- RevenueCat SDK, yeni analytics veya başka üçüncü taraf SDK eklenirse privacy manifest,
  ATT kararı, App Privacy ve tedarik zinciri denetimini yeniden yap.
- CloudKit Production şemasında destructive değişiklik yapmadan önce migration planı hazırla.
- Gerçek kullanıcı verisini debug/test amacıyla silme veya public log'a yazma.
