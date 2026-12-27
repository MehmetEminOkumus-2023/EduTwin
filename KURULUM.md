# EduTwin kurulumu (Supabase)

Site iki modda çalışır. `index.html` içinde Supabase ayarları boşsa **demo mod** (veriler tarayıcıda, örnek içerikli), doluysa **canlı mod** (veriler Supabase'de) açılır.

Jüri ve pilot sürümünde `index.html` içindeki `FEATURES` ayarları DM ve Hobi defterini varsayılan olarak kapatır; bu, mevcut veritabanı tablolarını değiştirmez.

## 1. Proje oluştur
1. supabase.com'da hesap aç, **New project** de.
2. Bölge olarak **Avrupa (Frankfurt)** seç. Çocukların verisi yurt dışında tutulur; bu, KVKK m.9 (yurt dışına aktarım) kapsamındadır. Aydınlatma metnine ve raporuna yaz.
3. Veritabanı parolasını güvenli bir yere kaydet.

## 2. Şemayı kur
1. **SQL Editor** > New query.
2. `supabase/schema.sql` dosyasının tamamını yapıştırıp **Run** de.
3. Hata çıkmazsa tablolar, güvenlik kuralları (RLS), görünümler ve fonksiyonlar kurulmuştur.
4. Mevcut veritabanına özellikleri eklemek veya daha önce uygulanmış veli e-postası kayıt engelini kaldırmak için güncel `supabase/moderator-youtube-migration.sql` dosyasını çalıştır. Migration EduBot alanlarını, görsel atıflarını, yorum moderasyonunu, moderatör destek kutusunu, Hobi defteri, profil istatistikleri ve istek onaylı DM tablolarını kurar. Eski veli-onayı kayıtlarını silmez ve mevcut hesapların durumunu otomatik değiştirmez. Şema dosyasını var olan veritabanında tekrar çalıştırma.
5. `supabase/email-login-migration.sql` eski e-posta girişi migration'ıdır; mevcut kurulumda birleşik migration'ın yerine geçmez.
6. Dijital ikiz ağacı için `supabase/digital-twin-migration.sql` dosyasını çalıştır. Bu migration kişiye özel tamamlanma kayıtlarını ve güvenli kayıt fonksiyonunu ekler; eski `attempts` kayıtlarını ağaca aktarır. Tekrarlanabilir şekilde tasarlanmıştır.
7. Yeni eğitimlerde öğrenme hedefi ve Maarif odağı alanlarını kullanmak için `supabase/learning-goal-migration.sql` dosyasını çalıştır. Bu migration eski içerikleri değiştirmez; hedef/odak bilgisi olmayanlar ekranda bu şekilde işaretlenir. Yeni arayüzü yayımlamadan önce migration'ı uygula.
8. Kurs kataloğu ve sıralı ders alanları için `supabase/course-catalog-migration.sql` dosyasını çalıştır. Bu migration mevcut içeriklerin alanlarını boş bırakır; yalnızca EduBot kurslarının seviyeli ders sırasını kullanır.
9. `supabase/server-scoring-migration.sql` dosyasını çalıştır. Migration eski doğru yanıt indekslerini `content_answer_keys` tablosuna taşır, `contents.questions` içinden temizler, doğrudan `attempts` yazımını kapatır ve `get_test_form` / `submit_test` RPC'lerini kurar. Eski deneme ve tamamlama kayıtları korunur. Bu migration'ı yeni `index.html` sürümünden önce uygula.
10. Yeni içeriklerde paralel A/B soru formları ve moderatör eşdeğerlik onayı için `supabase/parallel-forms-migration.sql` dosyasını çalıştır. Eski içerikler değiştirilmez; öğrenci ekranında "Eski biçim" etiketiyle önceki çift/tek soru bölmesi kullanılır.
11. Anonim pilot dışa aktarımı ve SUS yanıtları için `supabase/pilot-data-migration.sql` dosyasını çalıştır. Bu migration `server-scoring-migration.sql` sonrasında uygulanır; dışa aktarım RPC'si yalnızca onaylı moderatör oturumunda çalışır.

## 3. Giriş ayarları
**Authentication > Providers > Email** bölümünde:
- Yeni kurulumda **Confirm email** kapatılabilir. Öğrenciler gerçek e-posta ve takma ad ile kayıt olur.
- Öğrenciler girişte gerçek e-posta veya takma ad kullanabilir.
- E-posta doğrulaması açıksa moderatör başvurusu göndermeden önce e-postayı doğrula ve formu tekrar gönder.
- Parola uzunluğunu en az 8 yap.

## 4. İlk moderatörü oluştur
1. **Authentication > Users > Add user**: kendi e-postan ve bir parola ile kullanıcı ekle (Auto Confirm User açık olsun).
2. **SQL Editor**'de çalıştır (e-postayı kendininkiyle değiştir):
```sql
insert into public.profiles (id, nick, age, grade, role, status)
select id, 'moderator1', 30, 'Diğer', 'moderator', 'onaylı' from auth.users where email = 'sizin@epostaniz.com';
```

## 5. Siteyi bağla
1. **Project Settings > API** sayfasından **Project URL** ve **anon public** anahtarı kopyala.
2. `index.html` dosyasında şu satırı bul ve doldur:
```js
const SUPABASE_URL='https://XXXX.supabase.co', SUPABASE_ANON_KEY='eyJ...';
```
3. **service_role** anahtarını asla dosyaya koyma. Yalnızca anon anahtar kullanılır; güvenliği RLS kuralları sağlar.

## 6. EduBot içeriklerini yükle
1. Onaylı en az bir moderatör hesabı olduğundan emin ol.
2. Supabase **SQL Editor**'de `supabase/edubot-seed.sql` dosyasının tamamını çalıştır.
3. Script, `EduBot` takma adını rezerv eder ve her biri 10 soruluk iki test, iki vlog senaryosu ve iki video-biçimli dersi onaylı içerik olarak ekler. İçeriklerde özgün SVG görselleri vardır; fotosentez dersinde CrashCourse'un İngilizce videosu tamamlayıcı kaynak olarak gömülür. Aynı script tekrar çalıştırıldığında içerikleri çoğaltmaz.
4. `EduBot` giriş yapabilen bir Auth hesabı değildir; Akif karakteriyle sunulan, takma adı başkalarının kaydına kapatılmış yapay zekâ sistem yazarıdır. İçerik kartlarında yapay zekâ etiketi görünür. Videolar gerçek kayıt değil, uygulamanın slayt akışında sunulan özgün metin senaryolarıdır.
5. Beş seviyeli kursu eklemek için `supabase/edutwin-courses-seed.sql` dosyasını çalıştır. Script 15 uzun metin dersini (hızlı okuma, basketbol ve başlangıç/orta/ileri Unity), her derse 10 soruluk ön/son test havuzunu ve ölçülebilir öğrenme hedeflerini EduBot adına onaylı olarak ekler. Kurslar tekrar çalıştırıldığında çoğalmaz. Unity dersleri resmî Unity 6.7 User Manual'a başvuru verir; diğer içerikler hız garantisi veya resmi spor kuralları yerine geçme iddiası taşımaz. Metinler yapay zekâ üretimidir; uzman incelemesi ve pilot verisiyle doğrulanmalıdır.

## 7. Yayınla
Önce veritabanı migration'larını (dijital ikiz, öğrenme hedefi, kurs kataloğu, sunucu puanlaması, paralel form ve pilot veri migration'ları dahil), ardından `edubot-seed.sql` ve `edutwin-courses-seed.sql` dosyalarını çalıştır; sonra yeni arayüzü Vercel veya başka bir statik barındırıcıya yükle. Böylece veritabanı ile yeni arayüz arasında sürüm uyumsuzluğu oluşmaz. Supabase'de **Authentication > URL Configuration** bölümüne site adresini ekle.

## Nasıl çalışır
- **Öğrenci:** takma ad, yaş (en az 15; veritabanı 15 altını reddeder), sınıf, e-posta ve parola ile kayıt olur. 18 yaş altı için veli e-postası veya e-posta onayı istenmez; hesap yine moderatör onayını bekler. `EduBot` takma adı rezerve edilmiştir.
- **Üretici başvurusu:** aydınlatma, ayrı açık rıza ve (18 altı için) veli bilgisi alınır. Veli onayı, imzalı form teslim edildikten sonra moderatör tarafından kaydedilir. Ardından moderatör rütbeyi onaylar. Tüm adımlar `consents` tablosunda zaman damgalı tutulur.
- **Puan:** `contents_feed` görünümü her içerik için öğrenme kazancı ve değerlendirme istatistiklerini hesaplar. Başkalarının tekil deneme satırları kimseye açılmaz. XP sunucuda (`my_xp`) hesaplanır, öğrenci değiştiremez.
- **Dijital ikiz ve puanlama:** `get_test_form` yalnızca atanmış formun sorularını verir; `submit_test` cevapları sunucuda puanlayıp ilk denemeyi `attempts` ve `learning_completions` tablolarına yazar. Eski `record_learning_completion` fonksiyonu korunur ancak authenticated istemcilerce çağrılamaz. Öğrenci yalnızca kendi ağacını okuyabilir; üretici puanına yalnızca başka öğrencilerin onaylı eğitimlerdeki ilk denemeleri katılır.
- **Soru formları:** yeni içeriklerde her öğrenme hedefi için bir A ve bir paralel B sorusu yazılır (en az beş çift). Öğrenciye kullanıcı/içerik kimliğine bağlı deterministik bir sıra atanır; moderatör yeni içeriği onaylarken formların eşdeğerliğini işaretler. Eski havuzlar önceki sırayla çift/tek bölünme yöntemiyle çalışır.
- **Pilot ve SUS:** moderatör CSV dışa aktarımında sabit rastgele anonim kod kullanılır; ad, takma ad, e-posta ve yaş dışarı verilmez. SUS formu yalnızca anonim kod ve on adet 1–5 yanıt alır; puan, tek maddeler `(yanıt−1)`, çift maddeler `(5−yanıt)` toplamı ×2,5 ile hesaplanır.
- **Öğrenme hedefi:** yeni içeriklerde 10–240 karakterlik gözlenebilir hedef ve içerik üreticisinin beyan ettiği Maarif odağı gerekir. Etiket resmî MEB kazanımı/onayı değildir; eski içerikler hedef bilgisi olmadan kalabilir.
- **Kurslar:** Keşfet'te seviye ve konuya göre filtrelenir; kurs sayfası sıralı dersleri, hedefleri ve öğrencinin tamamlanma oranını gösterir. Dersler arasında ön koşul kilidi yoktur; öğrenci istediği derse geçebilir. Tamamlama, mevcut öğrenci hesabının ders ilerlemesiyle hesaplanır.
- **Moderatör başvurusu:** giriş ekranından e-posta, parola, 50–3000 karakterlik özet ve en çok 5 MB PDF/DOC/DOCX CV gönderilir. CV'ler özel `moderator-cvs` deposunda saklanır; yalnızca başvuru sahibi ve moderatörler erişebilir. Onay, Auth kullanıcısına moderatör profili verir.
- **Video bağlantısı:** içerik üreticileri video içeriklerine isteğe bağlı YouTube bağlantısı ekleyebilir. Oynatıcı gizlilik geliştirilmiş YouTube alan adını kullanır.
- **Görseller:** EduTwin çizimleri `assets/lessons/` içindedir. Üreticiler HTTPS görsel URL'si, alternatif açıklama ve kaynak/atıf girebilir; harici görselin sunucusuna istek gidebileceğini unutmayın.
- **Yorumlar:** dersi tamamlayan öğrenci 2–500 karakterlik yorum gönderir. Moderatör yayınlar/reddeder; kullanıcılar yayınlanan yorumları bildirebilir.
- **Hobi defteri:** öğrenciler konu başlığı ve yanıt paylaşabilir; paylaşımlar anında görünür. Kullanıcılar kendi paylaşımlarını silebilir, uygunsuz içeriği bildirebilir; moderatörler bildirilen konuyu/yanıtı akıştan kaldırabilir.
- **Profiller:** yalnızca onaylı öğrencilerin takma adı, XP/seviyesi, topluluk paylaşımı ve üretici öğrenme puanı görünür. E-posta ve yaş profilde gösterilmez.
- **Akran DM:** ilk mesaj bir istek olarak gider; alıcı kabul edene kadar yeni mesaj gönderilemez. Engelleme ve DM bildirme vardır. Özel mesaj içeriğini moderatör yalnızca bildirim geldiğinde görür.
- **Destek kutusu:** öğrenci başına aynı anda bir açık moderatör destek görüşmesi bulunur. Moderatör görüşmeyi kapatınca öğrenci yeni bir konu başlatabilir. Paylaşımlar ve sohbetler canlı anlık bildirim kullanmaz; ilgili sayfadaki yenileme düğmesiyle güncellenir.
- **Rıza geri çekme:** üretici rütbesi kalkar, yayındaki içerikler incelemeye geri döner, üretici başvurusundaki veli bilgisi silinir.

## Bilinen sınırlar
- Canlı modda doğru yanıtlar `content_answer_keys` tablosunda tutulur; öğrenci rolü bu tabloyu okuyamaz. Puanlama `submit_test` RPC'sinde sunucuda yapılır. Demo modunda tarayıcı puanlaması kullanılır; pilotta yüksek önem taşıyan sınavlarda ayrıca denetim gerekir.
- Yeni içeriklerde en az beş A/B paralel soru çifti gerekir. Eski içerikler eski çift/tek soru bölmesiyle çalışır ve öğrenci ekranında "Eski biçim" olarak işaretlenir.
- Topluluk konuları anında yayımlanır; üretim ortamında kullanmadan önce bildirim kuyruğunun takibi ve içerik/hesap müdahale süreci belirlenmelidir. Henüz gönderi sıklığı sınırı ve canlı bildirim yoktur.
- DM isteği kabul/ret edildikten sonra aynı iki hesap arasında yeni bir istek açılamaz; ret ve engelleme kullanıcı sınırı olarak uygulanır.
- Video dosyası yükleme canlı modda yok (depolama için Supabase Storage eklenmeli).
- CV dosyaları kişisel veri içerir; saklama ve silme süresi için proje politikasını belirleyin.
- Ücretsiz planın limitlerini ve kullanılmayan projelerin duraklatılma kuralını Supabase sitesinden güncel olarak kontrol et.
- Takma ad kullanıcının tek kimliğidir; parolayı unutan öğrenci için sıfırlama yoktur (moderatör panelden parola yenileyebilir).
- Gerçek çocuk kullanıcılarıyla kullanmadan önce geçerli hukuki yükümlülükleri uzmanla doğrulayın; bu prototip hukuki uygunluk garantisi vermez.
