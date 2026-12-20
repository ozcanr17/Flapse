# Arşiv: Agent Kit yöntem kaynakları

Bu paketin yönergeleri Türkçe olarak yeniden yazıldı. Aşağıdaki açık kaynak çalışmalar yöntem seçimine katkıda bulundu. Bağlantılar isteğe bağlıdır. Çalışmak için bu depoların içeriğini indirmen gerekmez.

| Kaynak | Pakete alınan fikir | Nasıl uyarlandı? |
|---|---|---|
| [Karpathy Skills](https://github.com/forrestchang/andrej-karpathy-skills) | Varsayımları sınama, yalın çözüm ve dar değişiklik | Temel ilkeler ana dosyada bir kez anlatılır. |
| [Superpowers · sistematik hata ayıklama](https://github.com/obra/superpowers/blob/main/skills/systematic-debugging/SKILL.md) | Belirtiyi üretme, nedenleri ayırma ve küçük deney | Sonuçsuz tekrarı kesme ve ilk yanlış kararı bulma. |
| [Superpowers · teslim öncesi doğrulama](https://github.com/obra/superpowers/blob/main/skills/verification-before-completion/SKILL.md) | Başarı iddiası için güncel kanıt | Son değişikliğin geçersiz kıldığı kanıtlar yenilenir. |
| [Engineering Skills · TDD](https://github.com/mattpocock/skills/blob/main/skills/engineering/tdd/SKILL.md) | Dış davranışı her defasında bir örnekle sınama | Önce hatayı yakalayan küçük test, sonra en yakın geçerli davranış. |
| [Impeccable](https://github.com/pbakaus/impeccable) | Görsel hiyerarşi, tutarlılık ve kullanışlılık incelemesi | Yerel masaüstü ve web ekranlarında klavye, dar alan ve işlem durumları. |
| [Planning with Files](https://github.com/OthmanAdi/planning-with-files) | Çalışma durumunu oturum dışına taşıma | Yarım işi kısa bir devir notuna, kalıcı dersleri ayrı ve isteğe bağlı kayda alma. |
| [Agent Skills · kod kalitesi](https://github.com/addyosmani/agent-skills/blob/main/skills/code-review-and-quality/SKILL.md) | Değişikliği farklı riskler açısından inceleme | Somut girdiye, etkiye ve tekrar yoluna göre bulgu sıralama. |

Birbirini yineleyen plan, kontrol ve rapor adımları her görevde çalıştırılmaz. Pakette dış komut çağıran kancalar, arka plan süreçleri veya otomatik güncelleme yoktur. Kaynak projelerin kendi kurulumları ve yürütme akışları pakete dahil edilmedi.
