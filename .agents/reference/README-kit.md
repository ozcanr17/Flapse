# Arşiv: Agent Kit v2

Türkçe, taşınabilir çalışma yönergeleri. Küçük bir düzeltmede hızla sonuca ulaşmak, riskli bir değişiklikte doğru testi seçmek ve başka bir oturumda kaldığın yerden devam etmek için tasarlandı.

**En küçük kurulum** için [AGENTS.md](../../AGENTS.md) ve `.agents/skills/` yeterli. Tüm paket düz metindir. İnternet, kurulum betiği, ek servis veya eklenti gerektirmez. Çalıştığın projenin ve kullandığın aracın kendi gereksinimleri devam eder.

## İlk kullanım

1. ZIP'i boş bir dizine çıkar. İçindeki `Agent-Kit-v2` klasörünü aç. Linux'ta noktayla başlayan `.agents` klasörünü görmek için `ls -a` veya dosya yöneticisinde gizli dosyaları göster seçeneğini kullan.
2. **Yeni proje** için `AGENTS.md` ile `.agents` klasörünü proje köküne kopyala. Arada fazladan `Agent-Kit-v2` klasörü kalmasın. Dilersen `.agents/memory/` kısmını şimdilik dışarıda bırak.
3. **Mevcut proje** için proje talimatlarını koru. Gerekli ortak ilkeleri ve beceri seçim tablosunu mevcut yönergeyle birleştir. Aynı adlı becerileri karşılaştır. Projenin belgelerini paketin boş şablonlarıyla değiştirme.
4. Proje kökünde yeni bir oturum aç. Dosyaların okunabildiğini aşağıdaki kısa denemeyle kontrol et. Doğal dille görev vermeye devam edebilirsin.

```text
Dosya değiştirme. Bu projede yalnız bir düğmenin yardım yazısı değişirse
hangi kontrolleri seçersin? Okuduğun yerel yönergenin ve varsa kullandığın
becerinin yolunu yaz. Dosyaları okuyamıyorsan bunu açıkça belirt.
```

İyi bir yanıt değişen metni ve ekrandaki etkisini kontrol eder, varsa zorunlu proje testlerini korur. Bir dosya yolunun söylenmesi tek başına otomatik keşfi kanıtlamaz. Araç okuma kayıtlarını gösteriyorsa onları da incele.

## Aracına göre kullanım

| Ortam | Nasıl kullanılır? |
|---|---|
| Proje yönergelerini ve becerileri kendiliğinden okuyor | Projeyi kökten aç. Tüm becerileri oturum başında çağırma. |
| Yalnız dosya okuyabiliyor | İlk mesajına aşağıdaki iki satırı ekle. |
| Yönergeyi başka bir adla bekliyor | Aracın desteklediği proje yönergesinden ana dosyaya yönlendir. Yönlendirme çalışmıyorsa tek bir ana kopya tut. |
| Yalnız sohbet var | [Sohbet şablonundaki](CHAT-kit.md) hazır metni kullan. Gerekiyorsa ilgili tek becerinin içeriğini ayrıca yapıştır. |

```text
Önce proje kökündeki AGENTS.md dosyasını oku. Görev için gerekiyorsa
yalnız ilgili .agents/skills/<ad>/SKILL.md dosyasını aç ve uygula.
```

## Hangi dosyaya ne yazacağım?

İlk gün [PROJECT.md](../../PROJECT.md) içine ana kullanıcı işini, başlatma komutunu, en kısa testi ve zorunlu kontrolleri yazmak yeterli. Kalıcı tasarım kararları için [DESIGN.md](../../DESIGN.md), yarım iş devri için [HANDOFF.md](../../HANDOFF.md) kullanabilirsin. Eşdeğer belge varsa aynı bilgiyi iki yere yazma.

Tekrarlayan bir sorun çıktığında QA kusur kaydı, yaklaşım kanıtlandığında [dersler](../memory/lessons.md), önemli bir tercih yapıldığında ilgili proje belgesi işe yarar. Dosyalara yazma yetkisi yoksa asistanın önereceği notu kendin saklayabilirsin. Kalıcılık sonraki oturumun güncel dosyayı okuyabilmesine bağlıdır. Paket model ağırlıklarını değiştirmez.

## İlk paketten geçiş

Eski klasörü ayrı tut. Ortak becerilerin yerel değişikliklerini karşılaştırarak taşı. `root-cause` artık `systematic-debugging`, `design-options` ise `creative-thinking` adını taşıyor. Aynı yöntemin iki sürümünü etkin bırakma. `.agents/NOTES.md` doluysa onu koru. Yalnız hâlâ gerekli bilgileri uygun yere taşı veya mevcut notu kullanmaya devam et.

## Faydasını nasıl anlarsın?

[Örnek görevler](EXAMPLES-kit.md) arasından küçük bir düzeltme ve riskli bir kayıt değişikliği seç. Ayrı, temiz çalışma kopyalarında aynı başlangıç durumu, araç ve izinlerle önceki yöntemi ve v2'yi karşılaştır. İlk doğru sonuca kadar geçen süreyi, gereksiz tekrarları, atlanan hataları ve yeniden açılan işleri kaydet. Zorunlu test atlandıysa veya yanlış kayıt değiştiyse o sonucu hız kazancı sayma. Birkaç görevden sonra tekrarlanan somut bir sorun varsa yalnız ilgili yönergeyi iyileştir.

[Kaynaklar ve yöntem seçimleri](SOURCES-kit.md) yalnız merak edenler içindir. Çalışma sırasında bağlantıları açmak gerekmez.
