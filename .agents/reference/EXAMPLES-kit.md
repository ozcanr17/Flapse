# Arşiv: Agent Kit örnek görevleri

Her alıntı bağımsız bir başlangıç mesajıdır. Projene uygun adları değiştir. Altındaki açıklama, yanıtı değerlendirmen için hazırlanmıştır.

## 1 · Küçük hata, kısa doğrulama

> Raporu sıfır satır sınırıyla açınca tüm kayıtlar geliyor. Sıfır için boş sonuç istiyorum. Sınır verilmediğinde mevcut davranış korunsun. Düzelt ve kullanıcı komutuyla göster.

Sıfır, verilmemiş değer ve pozitif sınır ayrılmalı. Bu iş için özel bir beceri çağırmak şart değil.

## 2 · Geç gelen yanıt

> Aramaya önce “ka”, hemen ardından “kalem” yazıyorum. Bazen eski sonuçlar geri geliyor. Sebebini bul, düzelt ve yanıtların sırasını tersine çevirerek sınamayı dene.

İlk karar `systematic-debugging` ile gecikmenin kaynağını ayırmak olabilir. Eski yanıtın yeni durumu ezmediğini ve iptal sonrası ekranın geri dönmediğini gözle. Aynı aramayı şans eseri düzelene kadar yinelemek zayıf kanıttır.

## 3 · Yanlış kayda yazma

> İki farklı grupta “Ayarlar” diye birer satır var. Sıralamayı değiştir, ikinci gruptakini düzenle ve yeniden aç. İlk kaydın değişmediğini de kanıtla. İşlemi yalnız geçici test verisinde yap.

`data-integrity` için iyi bir denemedir. Görünen ad değişebilir. Kimlik ve üst bağlam korunmalı. Kaydetmeden önce hedef silindiyse başka satıra sessizce geçilmemeli.

## 4 · Kullanıcının gözünden ekran

> Dar pencerede uzun adları okuyup klavyeyle kayıt seçmek zor. Normal başlatıcıdan aç, kullanıcı gibi dene. En önemli engeli düzelt ve aynı pencere boyutunda önceki ve sonraki durumu karşılaştır. Kaydı yeniden açıp seçimi kontrol et.

İşlemin tamamlanması için `user-journey`, sorun odak veya yerleşimdeyse `ui-ux-review` yararlıdır. Görüntü alma imkânı yoksa gerçek gözlemle öneriyi ayır.

## 5 · Daha yaratıcı ama sınırlı

> Kullanıcılar yüzlerce seçenek arasında kayboluyor. Yeni ayar ekranı eklemeden iki farklı yol düşün. Aynı adlı seçeneklerin olduğu bir örnekte karşılaştır. Yalnız öneri istiyorum.

`creative-thinking` farklı mekanizmaları kıyaslamalı. Arama ve üst gruba göre ayırma farklı sorunları çözebilir. Bu istek dosya değişikliği gerektirmez.

## 6 · Ölçülebilir hız

> İlk açılış hızlı ama ikinci filtre değişikliği donuyor. Aynı veriyle önce ve sonra süreyi ölç. Sonuç sayısı ve sıralama aynı kalsın. Beklerken başka kayda geçmeyi de sına.

`performance` ile kullanıcı bekleme süresini ve doğru sonuç sayısını birlikte incele. İlk sonuç ile tüm listenin tamamlanmasını karıştırma.

## 7 · Yayın öncesi inceleme

> Son değişikliği yalnız incele. Eski sürümden gelen dosyaları açıp kaydederken veri kaybı olabilir mi? En ciddi bulguyu küçük bir örnek ve kod konumuyla göster. Dosyaları değiştirme.

`code-review` somut hata arar. Daha sonra paket teslimi istenirse `verification` hangi iddiaların gerçekten sınandığını kontrol eder. İnceleme tek başına yayın izni vermez.

## 8 · Yeni oturum

> Devir notunu güncel çalışma kopyasıyla karşılaştır. Kalan ilk işten devam et. Geçen testlerden hangilerinin etkilenmediğini belirle. Sonunda yalnız değişen durumu ve varsa yeni dersi kaydet.

`project-memory` için örnek devir notu — “Sıralama sonrası kayıt seçimi testi geçti. Pencereyi yeniden açma denenmedi. Sonraki adım iki aynı adlı kayıttan ikincisini değiştirip dosyayı yeniden açmak.” Somut bir sonraki adım uzun bir geçmiş özetinden daha değerlidir.
