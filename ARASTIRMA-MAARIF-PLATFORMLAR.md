# EduTwin: Maarif Modeli ve Platform Araştırması

## Kısa sonuç

EduTwin'in mevcut güçlü yanı tek başına ağaç, rozet ya da kurs kataloğu değildir. Savunulabilir ürün hipotezi; öğrenci/akran üretimi, ön-test/son-testten hesaplanan öğrenme kazancı, akran değerlendirmesi ve kişiye özel dijital ikiz ağacının aynı öğrenme akışında birleşmesidir. Bu bileşenlerin tek tek benzerleri başka platformlarda bulunduğundan, araştırma patent veya kesin benzersizlik iddiasını desteklemez.

İncelenen resmî Maarif Modeli kaynakları; açık öğrenme çıktıları, beceri ve değerleri birlikte ele alma, süreç boyunca biçimlendirici ölçme, öğrenci öz/akran değerlendirmesi ve farklı öğrenci ihtiyaçlarına uyarlamayı vurgular. EduTwin'de ölçme ve akran puanı vardı; fakat eğitim içeriği açık, gözlenebilir bir öğrenme hedefine ve beyan edilmiş bir model odağına bağlanmıyordu. Bu eksik için içerik üretiminde hedef/odak alanları, eğitim ekranında hedef gösterimi ve Supabase şema desteği eklendi.

## Karşılaştırma

| Kaynak/ürün | Resmî sayfada doğrulanabilen yaklaşım | EduTwin açısından sonuç |
| --- | --- | --- |
| [Türkiye Yüzyılı Maarif Modeli – temel yaklaşım](https://tymm.meb.gov.tr/temel-yaklasim) | Bilgi, beceri, eğilim ve değerleri; öğrencilerin ilgi, ihtiyaç ve bireysel farklılıklarıyla birlikte ele alan öğretim programı çerçevesi. | Bu bir kurs pazaryeri değil, tasarım ölçütüdür. EduTwin'in “Maarif'e uygundur” diye resmî onay iddiası olamaz. |
| [Öğrenme çıktıları çerçevesi](https://tymm.meb.gov.tr/ogrenme-ciktilari-cercevesi) ve [öğretim programları](https://tymm.meb.gov.tr/ogretim-programlari) | Kavramsal ve alan becerileriyle birlikte eğilimler ve diğer beceri kümeleri; sınıf/ders bazında resmî programları inceleme olanağı. | Yeni eğitimlerde hedefi görünür kılmak ilk adımdır. Tam müfredat eşlemesi için sınıf, ders ve resmî çıktı kodunun öğretmen tarafından doğrulanması gerekir; mevcut form bu kodu doğrulamıyor. |
| [Ölçme ve değerlendirme](https://tymm.meb.gov.tr/olcme-degerlendirme) | Öğrenme çıktısına ulaşmayı süreç içinde izleme; geliştirici geri bildirim; öz/akran değerlendirmesi ve portfolyo gibi birden fazla öğrenme kanıtı. | Ön-son test ve akran değerlendirmesi mevcut ürünle örtüşüyor. Hedefe bağlı sorular teşvik ediliyor; öz değerlendirme/portfolyo ise ileri geliştirme alanı. |
| [Öğrenme-öğretme yaşantıları](https://tymm.meb.gov.tr/ogrenme-ogretme-yasantilari) ve [farklılaştırma](https://tymm.meb.gov.tr/farklilastirilmis-egitim) | Aktif, öğrenci merkezli, sorgulamaya/projeye/iş birliğine dayalı öğrenme; esneklik, bireysel farklılık ve farklılaştırılmış içerik/süreç/ürün. | Öğrenci üretimi ve akran etkileşimi iyi bir başlangıçtır; içeriklerin gerçek yaşam görevi ve farklı seviyelere göre alternatiflerle zenginleştirilmesi gerekir. |
| [EBA](https://www.eba.gov.tr/) | Resmî sayfa bu incelemede taşıma/DNS/TLS hatası nedeniyle okunamadı. | EBA'nın güncel özellikleri hakkında doğrulanmamış karşılaştırma yapılmadı. Erişilebilirlik sağlandığında ürün içinde öğretmen gözetimli bir inceleme ile tamamlanmalı. |
| [BTK Akademi](https://www.btkakademi.gov.tr/) | Resmî platform sayfası ve istemci yapılandırmasında kurs kataloğu, öğrenme yolculukları, oyunlaştırma ve son-test geçmişiyle ilişkili bileşenler görülebiliyor. | Katalog, öğrenme yolu ve oyunlaştırma EduTwin'e tek başına özgünlük sağlamaz. EduTwin'in farklılaşma hipotezi ölçülen akran öğrenmesi ile kişisel, alan bazlı ağacı birlikte kullanmasıdır. |
| [Udemy](https://www.udemy.com/) ve [eğitmenlik sayfası](https://www.udemy.com/teaching/) | Açık resmî sayfalar kurs pazaryerini ve eğitmenlerin kurs oluşturup yayımlamasını anlatıyor. Destek merkezi bu incelemede oturum açma sayfasına yönlendiği için ayrıntılı öğrenci araçları doğrulanamadı. | Kurs kataloğu ve içerik üretimi tek başına ayırt edici değildir. Kamuya açık kaynaklar, Udemy'nin EduTwin'in Hake ölçümü veya öğrenciye özel ağaçla aynı sistemi sunduğu ya da sunmadığı sonucunu çıkarmaya yetmiyor. |

## Üründeki farklılaştırıcı hipotez

1. **Öğrenme etkisi, yalnızca tamamlanma değil:** ön ve son test arasındaki Hake kazancı içerik puanlamasında kullanılır; küçük örneklemler önsel değerle dengelenir.
2. **Öğrencinin ürettiği ve akranın değerlendirdiği eğitim:** içerik üretimi moderasyon ve kaynak/özgünlük değerlendirmesiyle birlikte ele alınır.
3. **Kişiye özel dijital ikiz:** onaylı farklı eğitimler kişisel ağaca dal ekler; alan görünümü yeterli kanıt oluşana kadar “gözlem aşaması” olarak kalır.
4. **Hedef ile kanıtı bağlama adımı:** yeni içerikte ölçülebilir hedef ve Maarif odağı beyanı alınır; öğrenen hedefi test öncesinde görür.

Bu liste “dünyada ilk/benzersiz” iddiası değildir. BTK Akademi gibi platformlarda oyunlaştırma ve öğrenme yolları; Udemy'de kurs üretimi zaten bulunduğundan, jüri sunumunda özgünlüğü ayrı özelliklerle değil, ölçülebilir ve güvenli biçimde sınanmış bileşik tasarımla savunmak gerekir.

## TÜBİTAK 2204 için sonraki doğrulama

- Pilot içerikleri sınıf/ders ve ilgili resmî öğrenme çıktısı koduyla eşleştirip bir öğretmene doğrulatın. Formdaki üretici beyanını resmî müfredat eşlemesi gibi sunmayın.
- Hedef başına soru eşdeğerliğini ve madde kalitesini uzman görüşüyle inceleyin; örneklem sayısını, tamamlanmayanları ve kayıp veriyi raporlayın.
- Ön-son test ve öğrenme kazancını gerçek, izinli pilot verisiyle raporlayın. Demo içerik, simülasyon ve sentetik puanları gerçek bulgu gibi göstermeyin.
- Öz değerlendirme/portfolyo ve farklı seviyelere uyarlanmış etkinlikleri sonraki ürün araştırmasında değerlendirin.
- Gerçek öğrencilerle uygulamadan önce gerekli MEB izinleri, veli onamı, mahremiyet ve veri saklama süreçlerini tamamlayın.
