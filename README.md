# EduTwin (prototip)

Yeni Maarif Modeli'nin akran öğrenmesi yaklaşımını merkeze alan web tabanlı eğitim platformu prototipi.
Arayüz: `index.html`. Demo modunda sunucu gerekmez; tarayıcıda açılır ve veriler `localStorage`'da tutulur.

## Neler var
- Keşfet: ders, hobi, sportif aktivite, kişisel gelişim içerikleri (video, blog, test)
- Kurs kataloğu: seviye etiketli, sıralı dersler ve öğrenciye özel tamamlanma ilerlemesi
- Öğrenme akışı: 5 soruluk ön test → görsel/video/metin dersi → 5 soruluk son test → akran değerlendirmesi
- Canlı modda cevap anahtarları ayrı, RLS korumalı tabloda tutulur; öğrenci puanları `submit_test` RPC'sinde hesaplanır. Demo modu yerel puanlamayı korur.
- Yeni içeriklerde her kavram için A/B paralel soruları kullanılır; her formda en az beş madde bulunur ve moderatör eşdeğerlik onayı verir. Eski içerikler geriye dönük uyumludur.
- Jüri ve pilot sürümünde DM ve Hobi defteri kapalıdır; gerekçe: moderasyon kapasitesi ve 5651 kapsamı. Bu özellik bayrakları veritabanındaki tabloları veya kayıtları silmez.
- Simülasyon, beğeni-kalite ilişkisinin üç senaryosunu ve 50/50, 70/30, 80/20 puan ağırlıklarının sıralamaya etkisini gösterir; sentetik senaryolar gerçek kayıtları değiştirmez.
- Moderatör pilot CSV dışa aktarımı anonim kod kullanır; SUS yanıtları 10 maddeli, 1–5 ölçekli formdan kaydedilir ve standart SUS formülüyle puanlanır.
- İçerik üret: video (adım adım anlatım + YouTube bağlantısı), blog, test; yeni içeriklerde en az 10 soru ve açık öğrenme hedefi
- Maarif odağı beyanı: içerik üreticisi her yeni eğitim için kavramsal/alan becerisi, okuryazarlık, sosyal-duygusal öğrenme, eğilim veya Erdem-Değer-Eylem odağı seçer
- Görsel kaynaklar: özgün SVG ders çizimleri ve atıf bilgisiyle HTTPS görsel ekleme
- Akran yorumları: dersi tamamlayanlar yazar; yorumlar onay kuyruğundan geçer ve bildirilebilir
- Hobi defteri: anında yayımlanan konu başlıkları, yanıtlar, bildirme ve moderatör denetimi
- Profiller: takma ad, topluluk paylaşımları, XP/seviye ve üretici öğrenme puanı; e-posta ve yaş gizli
- Dijital ikiz ağacı: tamamlanan her farklı, onaylı eğitim kişisel ağaca bir dal ekler; alan göstergeleri son-test sonuçlarından türetilir
- DM: önce tek mesajlı istek, alıcı kabul edince sohbet; engelleme, bildirme ve moderatör inceleme kuyruğu
- Destek kutusu: öğrenci ile moderatör arasında ayrı, özel ve kayıtlı görüşme
- Öğrenme Etkisi Puanı: beğeniye değil, akranların öğrenme kazancına (Hake g) ve akran değerlendirmesine dayanır
- Seviyeler: öğrenen (XP) ve üretici (içerik, deneme, puan eşikleri)
- Üretici başvurusu: aydınlatma metni, ayrı açık rıza, 18 yaş altı için veli onayı, rızayı geri çekme
- Moderasyon kuyruğu, puan simülasyonu, 2204 eşleme tablosu
- CV ve başvuru özetiyle moderatör başvurusu; mevcut moderatörlerin onay/red akışı
- Video içeriklerinde gizlilik geliştirilmiş YouTube oynatıcısı
- Akif karakteriyle sunulan yapay zekâ içerik üreticisi EduBot için ayrılmış takma ad, altı örnek içerik ve hızlı okuma, basketbol, başlangıç/orta/ileri Unity alanlarında beş kurs (15 metin dersi)

## Maarif modeli ve platform araştırması
Resmî kaynaklara dayalı kapsam, karşılaştırma, doğrulanabilen farklılaştırıcılar ve araştırma sınırları için [platform ve Maarif araştırması](./ARASTIRMA-MAARIF-PLATFORMLAR.md) dosyasına bakın. Ürün içindeki Maarif odağı etiketleri içerik üreticisinin beyanıdır; resmî kazanım kodu veya MEB onayı değildir.

## Giriş ve veritabanı
Öğrenciler e-posta veya takma adla giriş yapabilir. Kayıtta 18 yaş altı için veli e-postası alınmaz; hesaplar moderatör onayını bekler. Ayar boşsa demo modda çalışır (moderatör: `moderator` / `2204demo`, güvenli değildir). Canlı kurulum ve EduBot içeriklerini eklemek için `KURULUM.md` dosyasına bakın.

## Bilinen sınırlar (2204 raporunda açıkça yazın)
- Maarif odağı içerik üreticisinin beyanıdır; resmî müfredat kazanım kodu, MEB onayı veya modelle tam uyum kanıtı değildir. Eski içeriklerde hedef/odak boş olabilir; bu içeriklerin test sonuçları hedef bazında yorumlanamaz.
- Gerçek kimlik/e-Devlet yaş doğrulaması yoktur; yaş beyanının doğruluğu doğrulanmaz.
- Örnek içerikler ve puanlar uydurmadır; simülasyon sentetik veridir.
- EduBot giriş yapabilen bir Auth hesabı değil, takma adı rezerve edilmiş ve açıkça yapay zekâ olarak etiketlenen sistem yazarıdır. Akif, botun kurgusal anlatıcı karakteridir. Ders slaytları yapay zekâ tarafından hazırlanmıştır; fotosentez dersindeki İngilizce CrashCourse videosu yalnızca tamamlayıcı, harici YouTube kaynağıdır.
- Yeni beş kurs EduBot tarafından hazırlanmış metin dersleridir; uzman incelemesi veya ölçülmüş öğrenme etkisi iddiası taşımaz. Hızlı okuma içeriği belirli hız artışı vaat etmez; basketbol pratikleri öğretmen/antrenör gözetimi ve güvenli alan gerektirir. Unity adımları sürüm ve proje ayarlarına göre doğrulanmalıdır.
- Örnek içerikler 5'er soruluk ön/son test kullanır; gerçek sınavlarda madde kalitesini ve ölçme geçerliğini ayrıca değerlendirin.
- Dijital ikiz alan göstergesi en az üç farklı eğitimden sonraki ortalama son-test sonucunu kullanır; daha az veride yalnızca gözlem aşaması gösterilir. Eşikler pilot verisiyle doğrulanmadan akademik yeterlik veya ustalık ölçüsü sayılmaz.
- Aydınlatma ve rıza metinleri taslaktır; topluluk ve DM özellikleriyle birlikte 5651/KVKK kapsamı için hukuki görüş alın.
- Akran DM'leri istek-onay, engelleme ve bildirme içerir. Konular anında yayımlanır; üretimde yeterli moderasyon kapasitesi ve istek/sıklık sınırları belirlenmeden gerçek öğrencilerle açmayın.
- 2204 için proje başvuruda tamamlanmış olmalı; öğrencilerle uygulama yapılacaksa MEB Araştırma Uygulama İzni ve veli onamı gerekir.

## Sonraki adımlar
Dijital ikiz göstergesini pilotta doğrulama, Supabase için `supabase/digital-twin-migration.sql` migration'ını uygulama, birim testleri (`node --test tests/digital-twin.test.cjs`), SUS kullanılabilirlik anketi, izinli pilot uygulama ve rapor.
