# EduTwin kurulumu (Supabase ve Resend)

Site iki modda çalışır. `index.html` içinde Supabase ayarları boşsa **demo mod** (veriler tarayıcıda, örnek içerikli), doluysa **canlı mod** (veriler Supabase'de) açılır.

## 1. Proje oluştur
1. supabase.com'da hesap aç, **New project** de.
2. Bölge olarak **Avrupa (Frankfurt)** seç. Çocukların verisi yurt dışında tutulur; bu, KVKK m.9 (yurt dışına aktarım) kapsamındadır. Aydınlatma metnine ve raporuna yaz.
3. Veritabanı parolasını güvenli bir yere kaydet.

## 2. Şemayı kur
1. **SQL Editor** > New query.
2. `supabase/schema.sql` dosyasının tamamını yapıştırıp **Run** de.
3. Hata çıkmazsa tablolar, güvenlik kuralları (RLS), görünümler ve fonksiyonlar kurulmuştur.
4. Mevcut veritabanına bu özellikleri eklemek için bunun yerine güncellenmiş `supabase/moderator-youtube-migration.sql` dosyasını çalıştır. Bu migration; moderatör/YouTube özelliklerine ek olarak veli e-posta onay tablolarını, güvenlik kurallarını ve 18 yaş altındaki mevcut hesapların yeniden onay gerektirmesini kapsar. Şema dosyasını var olan veritabanında tekrar çalıştırma.
5. `supabase/email-login-migration.sql` önceki, yalnızca e-posta girişi için hazırlanmış ara migration'dır; mevcut kurulumda birleşik migration'ın yerine geçmez. Güncel veli onay kolonları varsa bu dosyanın kayıt tetikleyicisi onları korur.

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

## 6. Veli onayı için Resend
Veli onay e-postası kodu `supabase/functions/parent-consent/index.ts` içinde hazır. Resend hesabı ve gizli API anahtarı sana ait olduğu için bu ayarları senin yapman gerekiyor. API anahtarını bana gönderme ve `index.html` içine yazma.

1. Resend hesabı oluştur veya hesabına gir ve bir API key oluştur; bu değeri gizli tut.
   - **Alan adın yoksa (yalnızca deneme):** Gönderici olarak `EduTwin <onboarding@resend.dev>` kullanabilirsin. Resend bu test göndericisiyle yalnızca Resend hesabındaki kendi e-posta adresine gönderime izin verir; gerçek velilere gönderim yapmaz. Testte veli adresi olarak Resend hesabındaki e-postayı kullan, öğrenci e-postası farklı olsun.
   - **Gerçek velilere gönderim için:** Bir alan adı edinip Resend **Domains** bölümünde ekle ve Resend'in verdiği DNS kayıtlarıyla doğrula. Örnek gönderici: `EduTwin <onay@ornekalanadiniz.com>`.
2. Önce Supabase **SQL Editor**'de `supabase/moderator-youtube-migration.sql` dosyasının tamamını çalıştır. Daha önce çalıştırdıysan tekrar çalıştırman gerekmez. Bu adım olmadan veli onay tablosu ve sunucu doğrulamaları bulunmaz.
3. Supabase Dashboard > **Edge Functions > Secrets** sayfasında aşağıdaki üç secret'ı ekle. Gizli anahtarı sadece `RESEND_API_KEY` değeri alanına yapıştır:
   - `RESEND_API_KEY`: Resend'de oluşturduğun API key
   - `EDUTWIN_FROM_EMAIL`: denemede `EduTwin <onboarding@resend.dev>`; canlıda doğrulanmış alan adındaki gönderici
   - `EDUTWIN_SITE_URL`: `https://edutwin-five.vercel.app`

   [EduTwin Supabase Function Secrets](https://supabase.com/dashboard/project/mtpcuronustiicwdlyam/functions/secrets)
4. Edge Function'ı göndermek için Windows'ta Supabase CLI gerekir. Scoop kurulu değilse önce [Scoop'u kur](https://scoop.sh/). Ardından PowerShell'de Supabase CLI'yi kur:
```powershell
scoop bucket add supabase https://github.com/supabase/scoop-bucket.git
scoop install supabase
```
5. Proje klasöründe PowerShell açıp Supabase projesine bağlan ve fonksiyonu dağıt:
```powershell
supabase login
supabase link --project-ref mtpcuronustiicwdlyam
supabase functions deploy parent-consent
```
`SUPABASE_URL`, `SUPABASE_ANON_KEY` ve `SUPABASE_SERVICE_ROLE_KEY` Supabase Edge Functions ortamında otomatik sağlanır. `parent-consent` fonksiyonu gelen öğrenci oturumunu ayrıca Auth API ile doğrular; ham onay token'ı yalnızca veliye e-postalanır, veritabanına SHA-256 özeti yazılır ve token 24 saat/tek kullanım ile sınırlandırılır. Yeniden gönderimler en az bir dakika aralıklıdır.

Supabase CLI bilgisayarda yoksa Scoop ile kurman gerekir. Resend anahtarı Vercel'e değil Supabase Function Secrets'a eklenir; Supabase CLI komutlarını da repo klasöründe çalıştır. Migration, secrets ve function deployment tamamlandıktan sonra 18 yaş altı bir test hesabıyla, öğrenci adresinden farklı bir veli e-postasına gönderim yaparak doğrula. Gerçek öğrencilerin hesaplarında test e-postası kullanma.

## 7. Yayınla
Projeyi Vercel veya başka bir statik barındırıcıya yükle. Supabase'de **Authentication > URL Configuration** bölümüne site adresini ekle. `EDUTWIN_SITE_URL` değeri de veli onay bağlantılarının gideceği yayımlanmış HTTPS adresi olmalıdır.

## Nasıl çalışır
- **Öğrenci:** takma ad, yaş (en az 15; veritabanı 15 altını reddeder), sınıf ve parola ile kayıt olur. 15–17 yaş için öğrenci adresinden farklı veli e-postası zorunludur. Resend tek kullanımlık onay bağlantısı gönderir; onay olmadan moderatör hesabı etkinleştiremez. Aydınlatma ve veli onayları sunucuda zaman damgalı kaydedilir.
- **Üretici başvurusu:** aydınlatma, ayrı açık rıza ve (18 altı için) veli bilgisi alınır. Veli onayı, imzalı form teslim edildikten sonra moderatör tarafından kaydedilir. Ardından moderatör rütbeyi onaylar. Tüm adımlar `consents` tablosunda zaman damgalı tutulur.
- **Puan:** `contents_feed` görünümü her içerik için öğrenme kazancı ve değerlendirme istatistiklerini hesaplar. Başkalarının tekil deneme satırları kimseye açılmaz. XP sunucuda (`my_xp`) hesaplanır, öğrenci değiştiremez.
- **Moderatör başvurusu:** giriş ekranından e-posta, parola, 50–3000 karakterlik özet ve en çok 5 MB PDF/DOC/DOCX CV gönderilir. CV'ler özel `moderator-cvs` deposunda saklanır; yalnızca başvuru sahibi ve moderatörler erişebilir. Onay, Auth kullanıcısına moderatör profili verir.
- **Video bağlantısı:** içerik üreticileri video içeriklerine isteğe bağlı YouTube bağlantısı ekleyebilir. Oynatıcı gizlilik geliştirilmiş YouTube alan adını kullanır.
- **Veli hesabı onayı:** öğrenci kayıt oturumu oluşmazsa öğrenci e-postasını doğrulayıp tekrar giriş yapmalı, bekleme ekranından veli e-postasını girmeli ve onayı göndermelidir. Mevcut 18 yaş altı hesaplar migration sonrasında veli adresini bu ekrandan ekleyip onayı yeniden alır.
- **Rıza geri çekme:** rütbe kalkar, yayındaki içerikler incelemeye geri döner, veli bilgisi silinir.

## Bilinen sınırlar
- Sorular ve doğru yanıtlar tarayıcıya gönderilir (testi tarayıcı değerlendirir). Ciddi bir sınav için puanlamayı sunucuya taşımak gerekir.
- Ön/son test 3'er soruyla kaba ölçer.
- Video dosyası yükleme canlı modda yok (depolama için Supabase Storage eklenmeli).
- CV dosyaları kişisel veri içerir; saklama ve silme süresi için proje politikasını belirleyin.
- Ücretsiz planın limitlerini ve kullanılmayan projelerin duraklatılma kuralını Supabase sitesinden güncel olarak kontrol et.
- Takma ad kullanıcının tek kimliğidir; parolayı unutan öğrenci için sıfırlama yoktur (moderatör panelden parola yenileyebilir).
- Gerçek öğrenci verisi için veli onamı ve MEB izni şartları sürer.
