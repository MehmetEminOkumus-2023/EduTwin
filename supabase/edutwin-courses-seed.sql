-- Run course-catalog-migration.sql before this idempotent EduBot course seed.
do $preflight$
begin
  if to_regclass('public.reserved_nicks') is null
     or to_regclass('public.contents_edubot_title_unique') is null
     or not exists (
       select 1 from information_schema.columns
       where table_schema = 'public' and table_name = 'contents'
       group by table_schema, table_name
       having count(*) filter (where column_name in (
         'author_display_name','learning_outcome','framework_focus',
         'learning_path_slug','learning_path_title','learning_path_summary',
         'learning_path_level','learning_path_order'
       )) = 8
     ) then
    raise exception 'Önce moderator-youtube-migration.sql, learning-goal-migration.sql ve course-catalog-migration.sql dosyalarını çalıştırın.';
  end if;
end
$preflight$;

begin;

do $seed$
declare
  publisher_id uuid;
begin
  if exists (select 1 from public.profiles where lower(nick) = 'edubot') then
    raise exception 'EduBot takma adı zaten bir profile ait; kurslar yüklenmedi.';
  end if;

  select id into publisher_id
  from public.profiles
  where role = 'moderator' and status = 'onaylı'
  order by req_at
  limit 1;

  if publisher_id is null then
    raise exception 'EduBot kurslarını eklemek için onaylı bir moderatör hesabı gerekli.';
  end if;

  insert into public.reserved_nicks(nick, reason)
  values ('edubot', 'Akif persona; EduTwin AI course content')
  on conflict (nick) do nothing;

  insert into public.contents (
    author_id, author_display_name, type, cat, title, summary, body, questions, status,
    learning_outcome, framework_focus, learning_path_slug, learning_path_title,
    learning_path_summary, learning_path_level, learning_path_order
  )
  select
    publisher_id, 'EduBot', item.content_type, item.cat, item.title, item.summary,
    item.body::jsonb,
    -- Rotate each choice set deterministically so correct answers do not cluster at one position.
    (
      select jsonb_agg(
        jsonb_build_object(
          'q', q.question->>'q',
          'o', jsonb_build_array(
            q.question->'o'->>((q.ordinality::int + item.learning_path_order) % 3),
            q.question->'o'->>((q.ordinality::int + item.learning_path_order + 1) % 3),
            q.question->'o'->>((q.ordinality::int + item.learning_path_order + 2) % 3)
          ),
          'a', (((q.question->>'a')::int - ((q.ordinality::int + item.learning_path_order) % 3) + 3) % 3)
        ) order by q.ordinality
      )
      from jsonb_array_elements(item.questions::jsonb) with ordinality as q(question, ordinality)
    ), 'onaylı',
    item.learning_outcome, item.framework_focus, item.learning_path_slug, item.learning_path_title,
    item.learning_path_summary, item.learning_path_level, item.learning_path_order
  from (values
    (
      'hizli-okuma', 'Hızlı Okuma: Anlama Odaklı Başlangıç',
      'Hızı tek başına hedeflemeden; okuma amacını belirleme, metin yapısını izleme ve anlamayı kontrol ederek kişisel okuma temposu geliştirme serisi.',
      'baslangic', 'blog', 'ders',
      'Hızlı Okuma 1: Amaca Göre Tempo',
      'Okuma amacını belirle, başlangıç temponu ölç ve anlamayı koruyarak uygun hız hedefi seç.',
      'Bir metnin amacını belirleyip başlangıç okuma temposunu ölçerek anlama kontrolüyle birlikte kişisel bir hedef oluşturur.',
      'okuryazarlik', 1,
      $json$"Bölüm 1 — Hızlı okumayı doğru tanımla\nHızlı okuma, her metni olabildiğince çabuk bitirmek değildir. İyi okur, amacına ve metnin güçlüğüne göre hızını ayarlar; ana düşünceyi kaçırmamak için gerektiğinde yavaşlar. Bir öykünün atmosferini izlemek, bir yönergedeki koşulları bulmak ve bir sınava hazırlanmak farklı dikkat biçimleri ister. Bu nedenle hız ile anlama birlikte düşünülmelidir. Hiçbir teknik herkeste aynı sonucu garanti etmez; bu kursta hız rekoru veya belirli sürede katlanma vaadi yoktur.\n\nBölüm 2 — Başlangıç düzeyini gözlemle\nKendine yaşına ve ilgi alanına uygun, daha önce okumadığın yaklaşık 300–500 kelimelik bilgilendirici bir metin seç. Telefonu sessize al, metni doğal temponda oku ve süreyi dakika olarak not et. Kelime sayısını süreye bölerek yaklaşık kelime/dakika değerini bulabilirsin. Bu sayı tek başına başarı puanı değildir; metnin zorluğu, yazı boyutu, dikkat ve kelime sayma yöntemi ölçümü etkiler. Okuduktan sonra metni kapatıp ana düşünceyi kendi cümlelerinle anlat ve metinden üç önemli ayrıntıyı hatırla.\n\nBölüm 3 — Anlama kontrolü koy\nOkuma sonunda şu soruları yanıtla: Metin hangi soruya cevap veriyor? Ana düşünceyi destekleyen iki kanıt ne? Yazar hangi sonucu çıkarıyor? Yanıtların belirsizse aynı metni daha hızlı okumaya çalışma; önce bölüm bölüm geri dönüp anlamı kur. Hedefin, okuma amacını karşılayan en rahat tempoyu bulmaktır. Bir yönergedeki küçük bir koşul, uzun bir anlatıdaki her ayrıntı kadar önemli olabilir.\n\nUygulama — Aynı türde ikinci bir metinle tekrarla\nBaşlangıç ölçümünü kaydettiğin metnin benzer uzunluk ve güçlükte başka bir örneğini seç. Bu kez okumadan önce tek cümlelik bir amaç yaz. Okuma süresini ve anladığın ana düşünceyi not et. İki ölçümü karşılaştırırken yalnızca daha kısa süreyi değil, hatırladığın kanıtları ve rahatlık düzeyini de düşün. Ölçümünü başkalarıyla yarışmak veya kendine tanı koymak için kullanma. Bu platform okuma hızını ölçmez; uygulama kişisel not olarak kalır."$json$,
      $json$[
        {"q":"Yaklaşık kelime/dakika hesabı nasıl yapılır?","o":["Kelime sayısı süreye bölünür","Süre kelime sayısıyla çarpılır","Kelime sayısı metin sayfasına bölünür"],"a":0},
        {"q":"400 kelimelik metni 4 dakikada okuyan birinin yaklaşık temposu nedir?","o":["40 kelime/dakika","100 kelime/dakika","1600 kelime/dakika"],"a":1},
        {"q":"Okumaya başlamadan önce ne belirlemek yararlıdır?","o":["Metnin rengi","Okuma amacı","Bitirme rekoru"],"a":1},
        {"q":"Yönerge okurken hangi tercih uygundur?","o":["Amaç için önemli koşulları dikkatle izlemek","Her satırı atlamak","Her metni aynı hızda okumak"],"a":0},
        {"q":"Başlangıç ölçümünde süreye ek olarak neyi kontrol etmelisin?","o":["Metnin ana düşüncesini hatırlayıp hatırlamadığını","Sayfadaki renk sayısını","Okuma sırasında kaç kez göz kırptığını"],"a":0},
        {"q":"Bir okuma çalışmasının işe yarayıp yaramadığını değerlendirirken neye bakılır?","o":["Yalnızca en kısa süreye","Anlama ve amaca birlikte","Başka birinin hızına"],"a":1},
        {"q":"Okuma sonunda ana düşünceyi anlatamıyorsan ne yapmak daha uygundur?","o":["Daha hızlı geçmek","Metni bölüm bölüm yeniden incelemek","Metni zorla ezberlemek"],"a":1},
        {"q":"Bir metni ikinci kez çalışırken hangi yaklaşım yararlıdır?","o":["Benzer güçlükte başka metin seçip sonucu karşılaştırmak","İlk metni anlamadan süreyi yarıya indirmek","Başkasının sonucunu kendi sonucu saymak"],"a":0},
        {"q":"Kelime/dakika değeri tek başına neden yeterli değildir?","o":["Metin güçlüğü ve anlama başarısını göstermez","Süre ölçülemez","Kelime sayısı hiçbir zaman bulunamaz"],"a":0},
        {"q":"Hızlı okuma eğitimi için hangi beklenti gerçekçidir?","o":["Herkes aynı oranda hızlanır","Anlamayı koruyup kişisel tempoyu gözlemlemek","Her metin bir dakikada biter"],"a":1}
      ]$json$
    ),
    (
      'hizli-okuma', 'Hızlı Okuma: Anlama Odaklı Başlangıç',
      'Hızı tek başına hedeflemeden; okuma amacını belirleme, metin yapısını izleme ve anlamayı kontrol ederek kişisel okuma temposu geliştirme serisi.',
      'baslangic', 'blog', 'ders',
      'Hızlı Okuma 2: Metin Yapısını İzle',
      'Başlık, paragraf ve bağlaçlardan yararlanarak metni tahmin et, bölümlere ayır ve önemli fikirleri bul.',
      'Metnin başlık ve paragraf yapısını kullanarak ana düşünceyi destekleyen bilgileri seçer ve anlamadığı noktaları belirler.',
      'okuryazarlik', 2,
      $json$"Bölüm 1 — Ön izleme ile zihninde bir harita kur\nOkumadan önce başlığı, alt başlıkları, paragraf uzunluklarını, görselleri ve varsa sonuç bölümünü gözden geçir. Bu kısa ön izleme, metnin konusunu ve olası düzenini tahmin etmene yardım eder; metni okumak yerine geçmez. Kendine tek bir soru sor: Bu metinden hangi bilgiyi öğrenmek istiyorum? Tahminin metinde doğrulanmazsa sorun değildir; yeni bilgiye göre beklentini güncelle.\n\nBölüm 2 — Paragrafı anlam birimi olarak kullan\nBir paragrafı okuduktan sonra kısa bir duraklama yap. Paragrafın tek cümlelik özünü söyle ve önemli örneği ya da kanıtı ayırt et. Bir paragrafta birden fazla fikir varsa küçük bölümlere ayır. Gözlerini belirli sayıda kelimeyi bir bakışta okumaya zorlamak veya her bağlacı atlamak anlamı bozabilir. Noktalama işaretleri ve cümle ilişkileri yazarın düşüncesini taşır; onları izlemek hızdan daha önemlidir.\n\nBölüm 3 — Bağlaçlar ve işaret sözcükleri\nÇünkü, ancak, örneğin, buna karşılık ve sonuç olarak gibi ifadeler fikirlerin ilişkisini gösterir. Ancak sözcüğünden sonra karşıtlık, çünkü sözcüğünden sonra gerekçe arayabilirsin. Tekrarlanan kavramlar, kalın yazılmış terimler ve örnekler ana düşünceyi destekleyebilir. Her vurgulu sözcük ana fikir değildir; paragrafın tümüyle ilişkisini kontrol et. Bilmediğin bir terim, cümleyi anlamanı engelliyorsa çevresindeki ipuçlarına bak ve güvenilir sözlükten doğrula.\n\nUygulama — Üç işaretli okuma\nİki veya üç sayfalık bir metinde önce başlık ve alt başlıklara bak. Okurken her paragrafın yanına kısa bir kenar notu yaz: soru, ana fikir veya kanıt. Anlamadığın yere soru işareti koy ve cümleyi bağlamıyla yeniden oku. Sonunda notlarını birleştirerek metnin savını ve onu destekleyen iki bilgiyi anlat. Süreyi kaydetmek istersen bunu yalnızca karşılaştırma için kullan; anlayamadığın bölümlerde yavaşlamak doğru bir stratejidir."$json$,
      $json$[
        {"q":"Okumadan önce başlık ve alt başlıklara bakmanın amacı nedir?","o":["Metnin olası yapısı hakkında ön fikir edinmek","Metnin tamamını okumadan bitirmek","Yazarın sonucunu değiştirmek"],"a":0},
        {"q":"Ön izleme metnin yerini tutar mı?","o":["Evet, okumaya gerek bırakmaz","Hayır, okuma için bir harita sağlar","Yalnızca uzun metinlerde tutar"],"a":1},
        {"q":"Paragrafı okuduktan sonra hangi kontrol yararlıdır?","o":["Özünü kendi cümlenle söylemek","İlk kelimeyi ezberlemek","Hemen sonraki sayfaya atlamak"],"a":0},
        {"q":"Bir paragrafta birden fazla fikir varsa ne yapabilirsin?","o":["Anlam birimlerine ayırabilirsin","Tüm noktalama işaretlerini atabilirsin","Her fikri aynı anda ezberleyebilirsin"],"a":0},
        {"q":"Ancak sözcüğü çoğunlukla neye işaret eder?","o":["Karşıtlık veya sınırlamaya","Zaman ölçümüne","Bir sayı işlemine"],"a":0},
        {"q":"Çünkü sözcüğünden sonra hangi ilişki aranır?","o":["Gerekçe","Renk","Sayfa numarası"],"a":0},
        {"q":"Bilinmeyen terim anlamı engelliyorsa hangi yaklaşım uygundur?","o":["Bağlam ipuçlarına bakıp güvenilir sözlükle doğrulamak","Rastgele anlam uydurmak","Cümlenin tamamını yok saymak"],"a":0},
        {"q":"Kenar notlarını yazarken hangi içerik işaretlenebilir?","o":["Paragrafın ana fikri veya sorusu","Her sözcüğün kopyası","Yalnızca sayfa kenarının ölçüsü"],"a":0},
        {"q":"Başlık tahmini metinle uyuşmazsa ne yapılır?","o":["Yeni bilgiye göre tahmin güncellenir","Metin hatalı kabul edilir","Okumaya son verilir"],"a":0},
        {"q":"Hızlı tarama sırasında hangi hata anlamı bozabilir?","o":["Cümle ilişkilerini ve önemli bağlaçları sürekli atlamak","Başlıkları önceden görmek","Paragrafları notlamak"],"a":0}
      ]$json$
    ),
    (
      'hizli-okuma', 'Hızlı Okuma: Anlama Odaklı Başlangıç',
      'Hızı tek başına hedeflemeden; okuma amacını belirleme, metin yapısını izleme ve anlamayı kontrol ederek kişisel okuma temposu geliştirme serisi.',
      'baslangic', 'blog', 'ders',
      'Hızlı Okuma 3: Hatırla, Özetle, Geliştir',
      'Okuduklarını kendi sözlerinle hatırlama, kısa not çıkarma ve sürdürülebilir bir çalışma planı kurma yöntemlerini uygula.',
      'Okuduğu metnin ana fikrini ve kanıtlarını hatırlama, kısa özet oluşturma ve anlama kontrolü içeren kişisel çalışma planı hazırlar.',
      'okuryazarlik', 3,
      $json$"Bölüm 1 — Hatırlama, yeniden okumaktan farklıdır\nBir metni kapatıp ana fikrini kendi cümlelerinle anlatmaya çalışmak, neyi gerçekten anladığını görmene yardım eder. Her satırı tekrar okumak tanıdıklık hissi oluşturabilir; bu his her zaman hatırlama anlamına gelmez. Önce zihninden geri çağır, sonra notlarına dönüp eksik veya yanlış noktaları düzelt. Bu çalışma bir sınav değildir; eksik hatırladığın yer, yeniden bakacağın bölümü gösterir.\n\nBölüm 2 — Kullanışlı kısa notlar\nNotu metnin kopyasına çevirmek yerine ana iddiayı, bir kanıtı ve kendi sorunu yaz. Örneğin üç sütun kullan: fikir, metindeki dayanak, benim sorum. Okuma sırasında her cümleyi işaretlemek önemli bilgiyi görünmez kılabilir. Birkaç anahtar sözcük ve kısa ifade çoğu zaman yeterlidir. Alıntı kullanman gerekiyorsa kaynağı belirt; kendi yorumunu yazarın iddiasından ayır.\n\nBölüm 3 — Aralıklı tekrar ve gerçekçi hedef\nAynı konuyu aralıklı kısa oturumlarda hatırlamaya çalış. İlk oturumdan sonra ertesi gün, birkaç gün sonra ve bir hafta içinde kısa geri çağırma denemeleri planlayabilirsin; ders takvimine göre süreyi ayarla. Bu aralıklar zorunlu reçete değildir. Her oturumda önce notlara bakmadan anlat, sonra eksiklerini tamamla. Hedefi yalnızca dakika veya sayfa sayısı olarak değil, açıklayabildiğin fikir ve çözebildiğin soruyla da tanımla.\n\nUygulama — Kendi mini protokolün\nBir hafta boyunca üç kısa okuma oturumu planla. Her oturumda amacını yaz, uygun zorlukta kısa bir bölüm seç, okuduktan sonra ana fikri ve iki kanıtı notlara bakmadan hatırla, sonra kaynağa dönüp doğrula. Süre ve anlama gözlemini ayrı kaydet. Bir gün yorgun veya dikkatin dağınıksa tempoyu azalt ya da ara ver. Baş ağrısı, göz yorgunluğu veya zorlanmada çalışmayı bırakıp bir yetişkine/uzmana danış; bu içerik sağlık önerisi değildir. Başarı, her metni aynı hızda bitirmek değil, okuma amacına ulaşmaktır."$json$,
      $json$[
        {"q":"Metni kapatıp ana fikri kendi sözlerinle anlatmak neyi gösterir?","o":["Hatırlama ve anlama durumunu","Okuma hızının kesin seviyesini","Yazarın yaşını"],"a":0},
        {"q":"Önce notlara bakmadan hatırlamaya çalışmanın yararı nedir?","o":["Gerçekten hatırlananla tanıdık geleni ayırmaya yardım eder","Eksik bilgiyi gizler","Her zaman tam puan getirir"],"a":0},
        {"q":"Kısa notta hangi bilgi yararlı olabilir?","o":["Ana iddia ve onu destekleyen bir kanıt","Metnin her cümlesinin aynısı","Sayfa renginin açıklaması"],"a":0},
        {"q":"Bir kaynaktan doğrudan alıntı yaparken ne gerekir?","o":["Kaynağı belirtmek","Yazarın sözünü kendi fikrin gibi sunmak","Bağlamı silmek"],"a":0},
        {"q":"Aralıklı tekrar nasıl uygulanabilir?","o":["Kısa hatırlama oturumlarını zamana yayarak","Tek seferde uykusuz kalarak","Her gün metni hiç düşünmeden açarak"],"a":0},
        {"q":"Tekrar oturumuna başlarken hangi sıra uygundur?","o":["Önce hatırlamaya çalış, sonra notlarla doğrula","Önce bütün yanıtları kopyala","Önce süreyi ikiye katla"],"a":0},
        {"q":"Anlamayı izlemek için hangi hedef daha yararlıdır?","o":["Açıklayabildiğin fikir ve çözebildiğin soru","Yalnızca geçen dakika","Sadece kaç kez sayfa çevirdiğin"],"a":0},
        {"q":"Okuma çalışmasında yorgunluk veya dikkat dağınıklığı varsa ne yapılabilir?","o":["Tempoyu azaltmak veya ara vermek","Kendini zorlayıp her şeyi atlamak","Daha hızlı okuyarak telafi etmek"],"a":0},
        {"q":"Bir haftalık okuma protokolünde hangi kayıtlar ayrı tutulur?","o":["Süre ve anlama gözlemi","Yalnızca başkalarının notu","Sadece kitap kapağı"],"a":0},
        {"q":"Bu kursun temel başarı ölçütü nedir?","o":["Okuma amacına anlayarak ulaşmak","Her metni aynı sürede bitirmek","En çok sayfayı göz gezdirerek geçmek"],"a":0}
      ]$json$
    ),
    (
      'basketbol-baslangic', 'Basketbola Başlangıç: Temel Beceriler ve Oyun',
      'Basketbolun temel amacını, top kontrolünü, pası, şut yaklaşımını ve takım oyununu güvenli, aşamalı pratiklerle öğren.',
      'baslangic', 'blog', 'spor',
      'Basketbol 1: Saha, Oyun ve Güvenlik',
      'Oyunun amacını ve temel ihlalleri tanı; güvenli antrenman alanı ve ısınma rutini oluştur.',
      'Basketbolun temel oyun amacını, yaygın ihlalleri ve güvenli antrenman öncesi hazırlığı açıklar.',
      'alan_becerisi', 1,
      $json$"Bölüm 1 — Oyunun amacı ve saha farkındalığı\nBasketbolda iki takım topu rakip potadan geçirerek sayı kazanmaya, kendi potasını savunmaya çalışır. Oyuncu topu kontrol ederken kurala uygun biçimde sektirir veya takım arkadaşına pas verir; topu elde tutarak koşmak serbest değildir. Takımlar saha içinde alan paylaşır ve topun nerede olduğu kadar takım arkadaşlarının konumunu da izler. Okul ve yerel liglerde saha ölçüsü, süre ve bazı uygulamalar değişebilir; antrenörün ve organizasyonun güncel kurallarını izlemek gerekir.\n\nBölüm 2 — Sayı, top kontrolü ve temel ihlaller\nYay çizgisinin içinden atılan basket genellikle iki, dışından atılan basket üç sayı değerindedir; serbest atışın değeri ve uygulaması organizasyon kurallarına göre değerlendirilir. Topun çizgi dışına çıkması, top sürmeyi bitirdikten sonra yeniden sürmeye başlamak ve topu sürmeden adım almak yaygın ihlal örnekleridir. Hakem veya öğretmen oyunu durdurduğunda tartışmak yerine düdüğü dinle, pozisyonu öğren ve oyuna güvenli biçimde dön. Temas ve faul kuralları yaş grubuna göre ayrıca açıklanmalıdır.\n\nBölüm 3 — Güvenli başlangıç\nDüz, kaymayan ve basketbola uygun zeminde, ayağı destekleyen spor ayakkabısıyla çalış. Başlamadan önce antrenör veya öğretmenin gözetiminde hafif koşu ve eklem hareketleriyle ısın; şiddetli ağrı varsa devam etme. Suya erişimin olsun, çevrende yeterli boşluk bırak ve topu yakalamaya hazır olmayan birine sert pas atma. Baş, boyun veya eklem yaralanması şüphesinde oyuna dönme; bir yetişkine haber ver ve yetkin sağlık görevlisinin yönlendirmesine uy. Bu ders tıbbi tavsiye değildir.\n\nUygulama — Sahayı tanı\nBir antrenörle saha çizgilerini ve potanın yerini belirle. Boş alan, güvenli duruş ve kontrollü hızla yürüyerek çizgileri takip et. Ardından top olmadan dur-kalk, yön değiştirme ve denge çalış. Her bölümden sonra nefesini ve rahatlığını kontrol et. Amaç ilk gün zorlayıcı kondisyon yapmak değil, güvenli alanı ve oyun işaretlerini tanımaktır. Kendi yaş grubun için geçerli resmi oyun kurallarını müsabaka öncesi öğretmeninden veya organizasyonun güncel kural kaynağından öğren."$json$,
      $json$[
        {"q":"Basketbol takımının temel amacı nedir?","o":["Rakip potaya sayı atıp kendi potasını savunmak","Topu sürekli saha dışında tutmak","Oyunu tek başına oynamak"],"a":0},
        {"q":"Top elindeyken koşmak yerine genel olarak ne yapılır?","o":["Top sürülür veya pas verilir","Top saklanır","Saha dışına çıkılır"],"a":0},
        {"q":"Basketbolda yay çizgisinin dışından atılan basket genellikle kaç sayıdır?","o":["Bir","İki","Üç"],"a":2},
        {"q":"Yay çizgisinin içinden atılan basket genellikle kaç sayıdır?","o":["İki","Üç","Dört"],"a":0},
        {"q":"Top sürmeyi bitirdikten sonra yeniden sürmeye başlamak hangi duruma örnektir?","o":["Yaygın ihlal","Serbest atış","Isınma hareketi"],"a":0},
        {"q":"Oyunun yerel kuralları hakkında ne yapılmalıdır?","o":["Antrenör veya organizasyonun güncel kuralları öğrenilmelidir","Her yerde kurallar aynıdır varsayılmalıdır","Kurallar hiç kontrol edilmemelidir"],"a":0},
        {"q":"Antrenman zemini nasıl olmalıdır?","o":["Düz ve kaymayan","Islak ve dar","Engellerle dolu"],"a":0},
        {"q":"Antrenmandan önce ne yapmak uygundur?","o":["Gözetim altında hafif ısınma","Birden yüksek tempolu şut denemek","Ağrıya rağmen başlamak"],"a":0},
        {"q":"Bir oyuncu topu yakalamaya hazır değilse pas nasıl olmalıdır?","o":["Sert biçimde doğrudan ona atılmamalı","Yüzüne doğru atılmalı","Daha hızlı atılmalı"],"a":0},
        {"q":"Baş veya boyun yaralanması şüphesinde hangi yaklaşım güvenlidir?","o":["Oyuna dönmeyip bir yetişkine haber vermek","Oyuna hemen devam etmek","Ağrıyı saklamak"],"a":0}
      ]$json$
    ),
    (
      'basketbol-baslangic', 'Basketbola Başlangıç: Temel Beceriler ve Oyun',
      'Basketbolun temel amacını, top kontrolünü, pası, şut yaklaşımını ve takım oyununu güvenli, aşamalı pratiklerle öğren.',
      'baslangic', 'blog', 'spor',
      'Basketbol 2: Duruş, Top Sürme ve Pas',
      'Dengeli temel duruşu, kontrollü top sürmeyi ve göğüs ile yerden pasın temel kararlarını uygula.',
      'Dengeli duruş, kontrollü top sürme ve uygun pas seçimini düşük hızda ve güvenli alan içinde uygular.',
      'alan_becerisi', 2,
      $json$"Bölüm 1 — Denge ve hazır duruş\nAyaklarını omuz genişliğine yakın aç, dizlerini rahatça bük ve ağırlığını iki ayağa dağıt. Gövdeni dengede tut; hareket edebilmek için ayak tabanlarını yere sabitleme. Başın yukarıda olsun ve çevreni gözle. Bu duruş tek bir zorunlu biçim değildir; beden ölçüsü ve antrenörün öğrettiği tekniğe göre küçük farklılıklar olabilir. Dengesini kaybediyorsan hızını azalt ve önce topsuz çalış.\n\nBölüm 2 — Kontrollü top sürme\nTopu avuç içinde taşımak yerine parmaklarınla kontrollü biçimde zemine yönlendir. Elini topun üst yanında tut; topu vücuduna yakın ve kontrol edebildiğin yükseklikte sektir. Başını sürekli topa eğmek yerine kısa bakışlarla top kontrolünü yokla, sonra çevreni izle. Önce baskı olmayan geniş bir alanda sağ ve sol elinle yavaş sür. Top kontrolü bozulursa dur, topu güvenle al ve daha düşük hızda yeniden dene. Topu rakibin ayağına veya yüzüne doğru bilinçli biçimde sürme.\n\nBölüm 3 — Pas ve iletişim\nGöğüs pasında topu iki elinle göğüs hizasında tut, hedefe dön ve kontrollü biçimde takım arkadaşına gönder. Yerden pasta topu alıcının önündeki boş alana sektir; pasın sekme yeri ve gücü mesafeye göre değişir. Baş üstü pası, görüş çizgisi ve takım düzeni uygunsa kullan. Pas vermeden önce alıcının hazır olduğuna bak, adını söyle veya göz teması kur. Pası yakalayan oyuncu topu vücudundan uzaklaştırmadan kontrol etsin.\n\nUygulama — Üç aşamalı kısa çalışma\nÖğretmen gözetiminde 2–3 metrelik güvenli aralıkla başlayın. Önce iki elinizle topu kontrollü biçimde alıp verin; sonra sabit göğüs pası ve yerden pas çalışın. Son aşamada bir kişi yavaşça sağa-sola hareket ederken diğer oyuncu pas açısını seçsin. Her pas turunda hedefin hazır olduğunu doğrulayın. Başarıyı hızla değil, pasın ulaşması, kontrolün korunması ve iletişimin açık olmasıyla değerlendirin. Alan kalabalıksa ya da yorulduysan ara ver."$json$,
      $json$[
        {"q":"Hazır duruşta ağırlık nasıl dağıtılır?","o":["Dengeli biçimde iki ayağa","Yalnızca topa","Dizleri kilitleyerek"],"a":0},
        {"q":"Dengeli duruşun amacı nedir?","o":["Hareket etmeye hazır ve kontrollü kalmak","Oyuncuyu tamamen hareketsiz yapmak","Topu saklamak"],"a":0},
        {"q":"Top sürerken topa nasıl yön verilmelidir?","o":["Parmaklarla kontrollü biçimde","Avuç içinde taşıyarak","Ayağa vurarak"],"a":0},
        {"q":"Top sürerken çevreyi görmenin yararı nedir?","o":["Takım arkadaşlarını ve boş alanı izlemek","Sahayı unutmak","Topu daha yükseğe fırlatmak"],"a":0},
        {"q":"Yerden pasın amacı nedir?","o":["Topu alıcının önündeki alanda sektirerek ulaştırmak","Topu tavana atmak","Topu saha dışına göndermek"],"a":0},
        {"q":"Pas vermeden önce hangi kontrol uygundur?","o":["Alıcının hazır olduğunu görmek","Gözleri kapatmak","En sert pası seçmek"],"a":0},
        {"q":"Top kontrolü bozulursa ne yapmak daha güvenlidir?","o":["Durup topu alarak daha yavaş yeniden denemek","Daha hızlı koşmak","Topu başka oyuncuya doğru savurmak"],"a":0},
        {"q":"Pas alıcısı topu nasıl kontrol etmelidir?","o":["Topu vücudundan uzaklaştırmadan","Yüzünü topa çevirip gözlerini kapatarak","Ayağıyla durdurarak"],"a":0},
        {"q":"İki oyunculu pas çalışması hangi mesafede başlamalıdır?","o":["Kısa ve güvenli mesafede","Sahanın iki ucundan sert pasla","Kalabalık bir geçiş yolunda"],"a":0},
        {"q":"Pas çalışmasının başarısı nasıl değerlendirilir?","o":["Kontrol, isabet ve iletişimle","Yalnızca en yüksek hızla","Kaç kez topun kaçtığıyla"],"a":0}
      ]$json$
    ),
    (
      'basketbol-baslangic', 'Basketbola Başlangıç: Temel Beceriler ve Oyun',
      'Basketbolun temel amacını, top kontrolünü, pası, şut yaklaşımını ve takım oyununu güvenli, aşamalı pratiklerle öğren.',
      'baslangic', 'blog', 'spor',
      'Basketbol 3: Şut, Savunma ve Takım Kararı',
      'Yakın mesafeden dengeli şut çalış, güvenli savunma duruşu al ve takım arkadaşlarınla alan paylaş.',
      'Yakın mesafeli şutun temel hareket sırasını ve kontrollü savunma duruşunu açıklar, küçük takım oyununda doğru karar verir.',
      'alan_becerisi', 3,
      $json$"Bölüm 1 — Yakın mesafeden şut\nŞut çalışmasına potaya yakın, rahat ve dengeli bir noktadan başla. Ayaklarını hedefe dönük ve dengede tut; topu iki elinle kontrol et, atış elinin topu yönlendirmesine izin ver. Diğer el topu yana itmeden destekler. Diz ve kol hareketini akıcı biçimde birleştir; bırakıştan sonra bileğini yumuşak biçimde aşağı yönelt. Bu ipuçları başlangıç gözlemidir, her oyuncunun tekniği aynı değildir. Öğretmenin önerdiği hareketi yavaşça dene ve isabet için gücü artırmak yerine önce denge ile yönü düzelt.\n\nBölüm 2 — Savunmada güvenli hareket\nSavunma oyuncusu rakibin önünde dengeli kalmaya ve pota ile top arasındaki alanı korumaya çalışır. Dizler rahat bükülü, gövde dengeli ve bakışlar oyuncu ile top arasındaki duruma açık olsun. Yana doğru küçük kayma adımları at; ayaklarını çaprazlayıp çarpışma riskini artırma. Rakibin yoluna son anda kontrolsüz biçimde girme, itme veya koluna vurma. Ellerini görünür ve kontrollü tut; faul ve temas sınırlarını öğretmeninden öğren. Bir oyuncu düşerse oyunu durdurup güvenliğini kontrol et.\n\nBölüm 3 — Takım oyunu ve karar\nTop sende değilken takım arkadaşına alan aç, savunmacını üzerine çekmeden boş bölgeye hareket et ve pas için görünür ol. Topu alan oyuncu önce çevresini tarasın: güvenli pas var mı, potaya yakın bir fırsat mı, yoksa topu koruyup takım düzenini kurmak mı gerekiyor? Savunmada topa koşmak her zaman en iyi karar değildir; pota çevresindeki alanı korumak ve takım arkadaşına yardım etmek de önemlidir. Karar verirken takımın belirlediği oyun planına uy.\n\nUygulama — Küçük ve kontrollü oyun\nBir öğretmen gözetiminde yakın mesafeden sırayla şut çalış, her atıştan sonra alanı boşalt ve başkasının şut yoluna girme. Ardından düşük tempolu üçe üç oyunda topu en az bir kez pasla paylaşmayı hedefle. Bir pozisyonu bitirdikten sonra şu üç noktayı konuş: Nerede boşluk vardı? Pas seçimi güvenli miydi? Savunma sırasında denge korundu mu? Rekabeti artırmak için sert temasa yönelme; yorgunluk veya ağrı hissedersen oyunu bırakıp yetişkine haber ver."$json$,
      $json$[
        {"q":"Başlangıç şut çalışması nereden yapılmalıdır?","o":["Yakın ve rahat bir mesafeden","Sahanın dışından","Dengesiz bir pozisyondan"],"a":0},
        {"q":"Şutta destek eli ne yapmalıdır?","o":["Topu yana itmeden desteklemelidir","Topu ters yöne savurmalıdır","Topu bırakıştan önce çekmelidir"],"a":0},
        {"q":"Savunmada yana hareket nasıl yapılmalıdır?","o":["Kontrollü küçük kayma adımlarıyla","Gözler kapalı koşarak","Ayakları sürekli çaprazlayarak"],"a":0},
        {"q":"Savunmada hangi davranıştan kaçınılmalıdır?","o":["Kontrolsüz biçimde itmek veya kola vurmak","Dengeli durmak","Takım arkadaşına yardım etmek"],"a":0},
        {"q":"Top sende değilken takım oyununa nasıl katkı sağlarsın?","o":["Alan açıp pas için görünür olursun","Takım arkadaşının önünü kapatırsın","Sahayı terk edersin"],"a":0},
        {"q":"Topu alan oyuncu karar vermeden önce ne yapmalıdır?","o":["Çevresini tarayıp seçenekleri görmelidir","Hemen gözlerini kapatmalıdır","Topu rastgele fırlatmalıdır"],"a":0},
        {"q":"Bir oyuncu düşerse öncelik nedir?","o":["Oyunu durdurup güvenliğini kontrol etmek","Üzerinden atlamak","Oyuna devam etmesini zorlamak"],"a":0},
        {"q":"Küçük oyun sonrası hangi sorular değerlendirmeye yardım eder?","o":["Boşluk, pas güvenliği ve denge","Oyuncuların ayakkabı rengi","Sahanın duvar yüksekliği"],"a":0},
        {"q":"Atıştan sonra saha güvenliği için ne yapılır?","o":["Şut yolunu boşaltmak","Pota altında beklemek","Topu başka oyuncuya doğru tekmelemek"],"a":0},
        {"q":"Ağrı veya aşırı yorgunlukta hangi yaklaşım uygundur?","o":["Çalışmayı bırakıp bir yetişkine haber vermek","Daha sert oynamak","Durumu gizlemek"],"a":0}
      ]$json$
    ),
    (
      'unity-baslangic', 'Unity ile Oyun Yapımına Giriş',
      'Unity Editor, sahne ve bileşen mantığından başlayıp basit bir 2D prototipi hareket, çarpışma, arayüz ve test adımlarıyla tamamla.',
      'baslangic', 'blog', 'ders',
      'Unity Başlangıç 1: Proje, Sahne ve Bileşenler',
      'Unity projesi ve sahnesi oluştur; GameObject, Transform ve Component ilişkisini küçük bir sahneyle açıkla.',
      'Unity projesinde sahne, GameObject, Transform ve Component kavramlarını ilişkilendirerek temel bir 2D sahne kurar.',
      'alan_becerisi', 1,
      $json$"Bölüm 1 — Proje ve sürüm seçimi\nUnity Hub üzerinden yeni bir 2D proje aç ve çalışma klasörünü anlaşılır bir adla kaydet. Eğitimde kullanılan menü adları sürüme göre değişebilir; sınıfın veya ekip arkadaşlarının kullandığı Unity sürümüyle aynı sürümü seçmek iş birliğini kolaylaştırır. İlk açılışta projenin hazır olmasını bekle, sonra sahneyi kaydet. Proje, sahneler, kod ve varlıkların birlikte tutulduğu bütündür; bir sahne ise oyunun belirli bir bölümünü veya menüsünü temsil eden düzenlenebilir çalışma alanıdır.\n\nBölüm 2 — GameObject ve Component düşüncesi\nHierarchy panelinde bir GameObject oluştur. GameObject'i sahnedeki bir nesnenin taşıyıcısı gibi düşünebilirsin; davranışını ve görünüşünü bileşenler belirler. Transform bileşeni konumu, dönüşü ve ölçeği tutar. Sprite Renderer 2D görseli gösterebilir; Collider2D nesneye çarpışma sınırı ekler. Bir bileşeni seçtiğinde Inspector'da özelliklerini görürsün. Bu ayrım, aynı nesne türüne farklı davranışlar eklemeyi mümkün kılar. Her problemi yeni bir GameObject ekleyerek çözmeye çalışma; var olan bileşenleri anlamak daha düzenli bir sahne kurar.\n\nBölüm 3 — Scene, Game ve Project panelleri\nScene görünümü düzenleme içindir; nesneleri yerleştirip sahneyi kurarsın. Game görünümü oyuncunun kamerasından görülecek çıktıyı gösterir. Project paneli dosyaları ve varlıkları, Hierarchy açık sahnedeki nesneleri listeler. Bir görseli veya betiği Project panelinde görmen, onun otomatik olarak sahnede olduğu anlamına gelmez. Dosyaları Assets içinde türlerine göre klasörle: Scenes, Scripts, Art ve Audio gibi. Dosyaları işletim sisteminden taşımak yerine mümkün olduğunca Unity içinden düzenle ki proje referansları korunsun.\n\nUygulama — İlk küçük sahnen\nYeni bir sahne aç, kaydet ve bir kamera ile bir 2D nesne ekle. Nesnenin Transform değerini değiştirip Scene ve Game görünümlerindeki farkı gözle. Bir bileşeni geçici olarak kapatıp sonucu karşılaştır, sonra geri aç. Sahne adlarını ve dosyalarını anlaşılır tut; her önemli değişiklikten sonra kaydet. Bu derste amaç oyun bitirmek değil, Editor'da nesnenin nerede, hangi bileşenlerle tanımlandığını bulmaktır. Resmî başvuru: Unity 6.7 User Manual, https://docs.unity3d.com/6000.7/Documentation/Manual/index.html"$json$,
      $json$[
        {"q":"Unity projesi genel olarak neyi içerir?","o":["Sahneler, kod ve varlıkları birlikte","Yalnızca tek bir görseli","Sadece oyunun son ekran görüntüsünü"],"a":0},
        {"q":"Sahne neyi temsil edebilir?","o":["Oyunun düzenlenebilir bir bölümünü","Yalnızca bilgisayar klasörünü","Bir ses dosyasının uzantısını"],"a":0},
        {"q":"GameObject'e davranış ve görünüşü çoğunlukla ne kazandırır?","o":["Component bileşenleri","Dosya adı","Klavye dili"],"a":0},
        {"q":"Transform bileşeni hangi bilgileri tutar?","o":["Konum, dönüş ve ölçek","Ses düzeyi ve e-posta","Oyuncu parolası"],"a":0},
        {"q":"Scene görünümü ne için kullanılır?","o":["Sahneyi düzenlemek ve nesneleri yerleştirmek","Yalnızca son oyunu yayımlamak","E-posta göndermek"],"a":0},
        {"q":"Game görünümü neyi gösterir?","o":["Kamera görüntüsünden oyun çıktısını","Sadece klasör yapısını","Kod dosyalarının listesini"],"a":0},
        {"q":"Project panelinde bir varlık görmek ne anlama gelir?","o":["Varlık projededir; sahnede kullanılıyor olmayabilir","Varlık oyunda mutlaka görünür","Varlık kendiliğinden hareket eder"],"a":0},
        {"q":"Assets klasöründe düzenli klasör yapısı neden yararlıdır?","o":["Dosyaları ve içerik türlerini bulmayı kolaylaştırır","Oyunu otomatik tamamlar","Tüm kod hatalarını kaldırır"],"a":0},
        {"q":"Unity sürümünü ekipte eşleştirmek neden yararlı olabilir?","o":["Menü ve proje davranışları sürüme göre değişebildiği için","Sahneler hiçbir zaman kaydedilmediği için","Her sürüm aynı dosya değildir diye"],"a":0},
        {"q":"İlk sahne çalışmasının temel amacı nedir?","o":["Editor'daki nesne ve bileşen ilişkisini anlamak","Bitmiş ticari oyun yayımlamak","Her bileşeni rastgele eklemek"],"a":0}
      ]$json$
    ),
    (
      'unity-baslangic', 'Unity ile Oyun Yapımına Giriş',
      'Unity Editor, sahne ve bileşen mantığından başlayıp basit bir 2D prototipi hareket, çarpışma, arayüz ve test adımlarıyla tamamla.',
      'baslangic', 'blog', 'ders',
      'Unity Başlangıç 2: C# Betiği ve Hareket',
      'Bir C# betiğini GameObject''e bağla; giriş, hız ve kare süresini kullanarak kontrollü hareket mantığı kur.',
      'C# betiğinin GameObject''e nasıl bağlandığını açıklar ve giriş, hız ile kare süresi arasındaki ilişkiyi kullanarak kontrollü hareket tasarlar.',
      'alan_becerisi', 2,
      $json$"Bölüm 1 — Betik nesneye nasıl bağlanır?\nUnity'de C# betiği, GameObject üzerinde çalıştırılan davranışı tanımlar. Scripts klasöründe anlamlı bir adla betik oluştur; sınıf adı ile dosya adının eşleştiğini kontrol et. Betiği sahnedeki uygun nesneye eklediğinde Inspector'da bileşen olarak görünür. Bir alanı Inspector'dan ayarlamak istiyorsan Unity'nin serileştirme kurallarını öğren ve gizli/özel bilgileri sahneye gömmemeye dikkat et. Kod ekledikten sonra Console'daki kırmızı hata mesajlarını önce çöz; derleme hatası varken beklenen davranış oluşmaz.\n\nBölüm 2 — Girdi ve hareket hesabı\nHareketi üç parçaya ayır: oyuncudan gelen yön girdisi, hareket hızı ve geçen süre. Yatay girdi −1 ile +1 arasında düşünülebilir; hız saniyedeki birim miktarını, kare süresi ise son güncellemeden geçen zamanı temsil eder. Yön × hız × deltaTime hesabı, farklı kare hızlarında hareketin daha tutarlı olmasına yardım eder. Bu, belirli bir kontrol API'sine bağlı olmayan temel fikirdir. Unity'nin klasik Input Manager'ı ve yeni Input System paketi farklı kurulum ve kullanım gerektirir; öğretmenin projesinde etkin olan sistemi seç ve resmi dokümantasyondaki güncel örneğe göre bağla.\n\nBölüm 3 — Fizik ile Transform farkı\nBir nesneyi doğrudan Transform üzerinden taşımak basit dekor veya fizik kullanmayan hareket için uygundur. Rigidbody2D ile fizik etkileşimi kullanıyorsan hareketi fizik güncellemesine ve ilgili gövde ayarlarına uygun biçimde yap; her karede Transform'u zorla değiştirmek çarpışmaları beklenmedik hâle getirebilir. Collider2D çarpışma sınırını tanımlar, Rigidbody2D ise fizik hareketine katılımı sağlar. Nesneleri katmanlara ayırmak ve çarpışma matrisini bilinçli kurmak, oyuncu ile dekorun yanlış etkileşmesini azaltır.\n\nUygulama — Ekranda kalan oyuncu\nBir oyuncu GameObject'i oluştur, hareket betiğini ekle ve küçük adımlarla yatay yönlendirmeyi dene. Önce klavye girdisini oku, yönü normalize et, hız ve deltaTime ile hareket miktarını hesapla. Sonra ekran sınırlarının dışına çıkmaması için pozisyonu sınırlayan bir yöntem seç; bu sınır değerleri kamera ve sahne boyutuna göre değişir. Play modunda tek değişkeni değiştirerek sonucu gözle. Bu bir başlangıç örneğidir; kullandığın Input System ve Unity sürümünün resmi dokümanını doğrulamadan kopyala-yapıştırla üretim kodu kabul etme."$json$,
      $json$[
        {"q":"C# davranış betiği Unity'de nasıl çalıştırılır?","o":["Uygun GameObject'e bileşen olarak eklenir","Yalnızca masaüstüne kaydedilir","Sahne adına dönüştürülür"],"a":0},
        {"q":"Kodda sınıf ve dosya adının eşleşmesini kontrol etmenin nedeni nedir?","o":["Unity'nin betiği tanımasına yardımcı olması","Sahnenin rengini değiştirmesi","Kamerayı otomatik taşıması"],"a":0},
        {"q":"Temel hareket hesabında hangi parçalar bulunur?","o":["Yön, hız ve geçen süre","Dosya adı, ses ve renk","Oyuncu e-postası ve parola"],"a":0},
        {"q":"DeltaTime ile hareket miktarını çarpmak neye yardımcı olur?","o":["Farklı kare hızlarında daha tutarlı harekete","Her bilgisayarda aynı çözünürlüğe","Kod hatalarının tamamının silinmesine"],"a":0},
        {"q":"Unity'de klasik girdi ve yeni Input System için ne yapılmalıdır?","o":["Projede etkin sistemi belirleyip ona göre örnek kullanmak","İkisini de ayarsız biçimde karıştırmak","Girdi okumayı tamamen kaldırmak"],"a":0},
        {"q":"Input Manager ile Input System hakkında hangi ifade doğrudur?","o":["Kurulumları ve kullanımları farklı olabilir","Her projede aynı ayarı kullanırlar","Sürüm ve paket farkı hiç yoktur"],"a":0},
        {"q":"Rigidbody2D kullanılan nesnede hareket nasıl ele alınmalıdır?","o":["Fizik güncellemesine ve gövde ayarlarına uygun","Her zaman fizik dışı Transform zorlamasıyla","Çarpışma sınırını silerek"],"a":0},
        {"q":"Collider2D temel olarak ne tanımlar?","o":["2D çarpışma sınırını","Oyun müziğini","Kullanıcı arayüzü metnini"],"a":0},
        {"q":"Kod derleme hatası görünüyorsa ilk yapılacak iş nedir?","o":["Console'daki hata mesajlarını çözmek","Hataları gizlemek","Oyunu hemen yayımlamak"],"a":0},
        {"q":"Hareket prototipini geliştirirken hangi deneme yöntemi yararlıdır?","o":["Tek değişkeni değiştirip Play modunda gözlemek","Aynı anda bütün değerleri rastgele değiştirmek","Test etmeden bitmiş saymak"],"a":0}
      ]$json$
    ),
    (
      'unity-baslangic', 'Unity ile Oyun Yapımına Giriş',
      'Unity Editor, sahne ve bileşen mantığından başlayıp basit bir 2D prototipi hareket, çarpışma, arayüz ve test adımlarıyla tamamla.',
      'baslangic', 'blog', 'ders',
      'Unity Başlangıç 3: Çarpışma, Arayüz ve İlk Prototip',
      'Oyuncu ve toplanabilir nesne için çarpışma mantığı, basit skor arayüzü ve oynanabilir prototip test akışı kur.',
      '2D prototipte oyuncu, toplanabilir nesne ve skor arayüzünün görevlerini ayırarak temel etkileşimi test eder.',
      'alan_becerisi', 3,
      $json$"Bölüm 1 — Çarpışmayı tasarla\nBasit bir 2D toplama oyununda oyuncu, toplanabilir nesne ve sınır/zemin farklı görevlere sahiptir. Görselin etrafına uygun Collider2D ekle; collider şekli görselden büyükse oyuncu nesneyi görmeden çarpışabilir. Rigidbody2D gerekip gerekmediğini etkileşime göre belirle. Trigger olarak işaretlenen alanlar fiziksel itme yerine bir temas olayı bildirebilir. Trigger ile normal çarpışmanın farkını küçük sahnede dene. Etkileşim koşulunu kodda açıkça tanımla; sahnedeki her çarpışmayı puan sayma.\n\nBölüm 2 — Skoru tek yerde tut\nToplanan nesnenin oyuncu ile temasında önce doğru nesne olduğundan emin ol, sonra nesneyi sahneden kaldır ve skoru bir kez artır. Aynı nesneden iki kez puan gelmesini engelle. Skor verisini kullanıcı arayüzünden ayrı bir değişkende veya küçük bir yönetici bileşende tut; böylece ekran metnini yenilemek oyun kuralını değiştirmez. TextMeshPro gibi güncel UI araçları projeye göre kullanılabilir; paket ve kurulum adını sürüm dokümanından doğrula. Arayüz metni kısa, okunaklı ve yeterli kontrastta olsun.\n\nBölüm 3 — Oynanabilir prototip ve hata ayıklama\nPrototip, tüm görselleri tamamlanmış oyun değildir; temel oyun döngüsünü deneyebileceğin küçük sürümdür. Başlat, hareket et, nesne topla, skorun değiştiğini gör ve yeniden başlat. Play modunda Console uyarılarını takip et. Nesne toplanmıyorsa collider boyutunu, Rigidbody2D ayarını, trigger seçimini ve olay koşulunu sırayla incele. Oyuncu ekran dışına çıkıyorsa kamera ve sahne sınırlarını kontrol et. Sorunu yeniden üretmek için hangi adımı yaptığını not et; rastgele ayar değiştirmek yerine tek bir olasılığı test et.\n\nUygulama — Mini kontrol listesi\nBir sahneye oyuncu, en az üç toplanabilir nesne ve skor metni ekle. Her nesne bir kez toplandığında skor artmalı; oyun tekrar başlatıldığında başlangıç değeri açıkça belirlenmeli. Kenar durumlarını da dene: oyuncu nesneye yandan değerse ne olur, aynı karede iki nesneye ulaşırsa skor tutarlı mı, sahne yeniden açıldığında eski nesneler kalıyor mu? Son olarak bir arkadaşından oyunu denemesini iste ve yönerge vermeden nerede takıldığını izle. Kullanıcı testi, yalnızca geliştiricinin kendi bilgisayarında çalıştırmasından farklı bilgi sağlar."$json$,
      $json$[
        {"q":"Trigger alanı çoğunlukla ne bildirir?","o":["Temas/örtüşme olayı","Dosyanın kaydedildiğini","Ses seviyesini"],"a":0},
        {"q":"Trigger ile normal çarpışmayı ayırmak neden önemlidir?","o":["Etkileşimin itme mi olay bildirimi mi olduğunu belirlemek","Oyunun başlığını değiştirmek","Kamerayı silmek"],"a":0},
        {"q":"Toplanabilir nesne puan artırmadan önce ne kontrol edilmelidir?","o":["Temasın doğru nesneyle olup olmadığı","Oyuncunun kullanıcı adı","Sahnenin dosya boyutu"],"a":0},
        {"q":"Aynı nesnenin iki kez puan vermesi nasıl önlenebilir?","o":["Toplandıktan sonra nesneyi kaldırıp durumu kontrol ederek","Skor arayüzünü gizleyerek","Oyuncuyu dondurarak"],"a":0},
        {"q":"Skor verisini UI metninden ayrı tutmanın yararı nedir?","o":["Oyun kuralı ile gösterimi birbirinden ayırmak","Her karede sahneyi yeniden yapmak","Metnin rengini zorunlu kılmak"],"a":0},
        {"q":"UI metni tasarlarken hangi nitelik önemlidir?","o":["Okunabilirlik ve yeterli kontrast","Çok küçük yazı","Arka planla aynı renk"],"a":0},
        {"q":"Toplama çalışmıyorsa hangi yaklaşım hata ayıklamaya uygundur?","o":["Collider, Rigidbody ve olay koşulunu sırayla kontrol etmek","Bütün ayarları aynı anda rastgele değiştirmek","Console'u kapatmak"],"a":0},
        {"q":"Bir sorunu yeniden üretme adımlarını not etmek ne sağlar?","o":["Hatanın kaynağını sistematik incelemeye yardım eder","Oyunu otomatik tamamlar","Skoru artırır"],"a":0},
        {"q":"Prototipin temel amacı nedir?","o":["Temel oyun döngüsünü deneyip öğrenmek","Tüm görselleri nihai hale getirmek","Hata ayıklamayı gereksiz kılmak"],"a":0},
        {"q":"Bir arkadaşın yönergesiz denemesini izlemek ne sağlar?","o":["Geliştiricinin fark etmediği kullanılabilirlik sorunlarını gösterir","Her oyuncunun aynı davranacağını kanıtlar","Tüm hataları otomatik düzeltir"],"a":0}
      ]$json$
    ),
    (
      'unity-orta', 'Unity Orta Seviye: Sistemleri Birleştir',
      'Prefab ve veri varlıklarını, durum yönetimini, olayları, arayüzü ve yerel kayıtları birleştirerek büyüyen bir Unity prototipini düzenle.',
      'orta', 'blog', 'ders',
      'Unity Orta 1: Prefab ve Veriyle İçerik Üretimi',
      'Tekrarlanan nesneleri prefab ile yönet; ScriptableObject gibi veri varlıklarını sahnedeki davranıştan ayır.',
      'Prefab ve veri varlığı kavramlarını kullanarak tekrar eden oyun nesneleri ile ayarlanabilir oyun verisini birbirinden ayırır.',
      'alan_becerisi', 1,
      $json$"Bölüm 1 — Prefab neyi çözer?\nBir prefab, tekrar kullanılabilir GameObject yapısını ve bileşen ayarlarını tanımlar. Aynı türden düşman, eşya veya arayüz öğesini her sahnede baştan kurmak yerine prefab örnekleri kullanırsın. Temel prefab güncellendiğinde örneklerin çoğu değişikliği alabilir; örneğe özel ayarlar ise override olarak kalabilir. Bu yüzden bir örneği değiştirdiğinde bunun yalnızca o örneğe mi yoksa bütün prefab'a mı uygulanacağını kontrol et. Prefab bir veri tabanı veya otomatik oyun tasarımcısı değildir; düzenli tekrarın başlangıç noktasıdır.\n\nBölüm 2 — Prefab düzeni ve sahneler\nÖnce küçük bir nesneyi prefab'a dönüştür, ardından sahneye birkaç örnek yerleştir. İsimleri ve klasörleri tutarlı kullan. Prefab içinde referans verilen görsel, ses veya betik dosyalarının yerini taşırken Unity referanslarını koru. Bir prefab'ı düzenledikten sonra onu kullanan tüm sahneleri kontrol et; değişiklik sahneye istemeden taşabilir. Büyük projede prefab varyantları ortak bir temel davranışı paylaşırken farklı görünüm veya ayarlara izin verir. Her varyantı ayrı prefab yapmak yerine gerçekten anlamlı farklılıkları seç.\n\nBölüm 3 — Veriyi davranıştan ayır\nDüşman canı, eşya açıklaması veya seviye ayarı gibi tekrar kullanılacak tanımları ScriptableObject türü bir veri varlığında tutmak uygun olabilir. Bu varlık, sahnedeki nesneden ayrı bir dosya olarak düzenlenebilir. Böylece denge değeri değiştirmek için her nesnenin kodunu düzenlemek gerekmez. Ancak veri varlığını çalışma sırasında değişen oyuncu kaydının tek deposu gibi kullanma; proje varlığı tasarım verisi içindir ve çalışma zamanı kalıcılığı farklı ele alınmalıdır. Veriyi nerede saklayacağını, kimlerin değiştireceğini ve sahneler arasında nasıl paylaşacağını açıkça belirle.\n\nUygulama — Üç farklı eşya\nBir toplanabilir eşya prefab'ı oluştur; görsel, collider ve etkileşim bileşenlerini ekle. Ardından üç farklı eşya türünün adını, puanını ve ikonunu veri varlıklarında tanımla. Sahnede her veri varlığından bir örnek oluştur ve doğru bilgilerin arayüzde göründüğünü test et. Bir temel prefab değişikliği yapıp tüm örnekleri gözden geçir. Son olarak yanlış veya eksik veriyle ne olacağını dene; boş ikon ya da sıfır değer için güvenli ve anlaşılır davranış belirle. Resmî Unity 6.7 User Manual: https://docs.unity3d.com/6000.7/Documentation/Manual/index.html"$json$,
      $json$[
        {"q":"Prefab hangi durumda özellikle yararlıdır?","o":["Tekrar kullanılacak GameObject yapısını yönetirken","Tek bir metni çevirmek için","Oyunu internete bağlamak için"],"a":0},
        {"q":"Prefab örneğindeki değişikliği uygulamadan önce ne kontrol edilmelidir?","o":["Değişikliğin yalnızca örneğe mi temel prefab'a mı ait olduğu","Klavye dilinin ne olduğu","Kameranın markası"],"a":0},
        {"q":"ScriptableObject benzeri veri varlığı ne için uygun olabilir?","o":["Tekrarlanan tasarım ayarlarını davranış kodundan ayırmak","Oyuncunun parolasını saklamak","Her çarpışmayı otomatik çözmek"],"a":0},
        {"q":"ScriptableObject tasarım verisi için uygundur; hangi kullanımda dikkat gerekir?","o":["Çalışma zamanı oyuncu kaydının tek deposu sayılmamalıdır","Her ikonun rengini gösteremez","Hiç değiştirilemez"],"a":0},
        {"q":"Prefab varyantı hangi yararı sağlayabilir?","o":["Ortak temeli koruyup anlamlı farklı ayarlara izin vermek","Tüm proje dosyalarını silmek","Kod hatalarını tamamen önlemek"],"a":0},
        {"q":"Varyant oluştururken hangi yaklaşım uygundur?","o":["Gerçekten anlamlı farklılıkları seçmek","Her küçük değişiklik için sınırsız varyant yapmak","Tüm değerleri gizlemek"],"a":0},
        {"q":"Prefab düzenlemesinden sonra hangi test yapılmalıdır?","o":["Prefab'ı kullanan sahnelerdeki örnekleri kontrol etmek","Sadece dosya adını değiştirmek","Oyunu test etmeden yayımlamak"],"a":0},
        {"q":"Dosyaları taşırken neden Unity içinden düzenleme tercih edilir?","o":["Proje referanslarını korumaya yardım eder","Dosyalar kendiliğinden küçülür","Sahne kaydetmeyi kapatır"],"a":0},
        {"q":"Bir eşya veri setinde ad, puan ve ikon kullanmanın amacı nedir?","o":["Türler arasında ayarlanabilir tanım sağlamak","Oyuncu oturumunu doğrulamak","Kamera hareketini kodlamak"],"a":0},
        {"q":"Eksik veri durumuna karşı ne yapılmalıdır?","o":["Güvenli ve anlaşılır varsayılan davranış test edilmelidir","Hata gizlenip oyun yayımlanmalıdır","Sahnedeki her nesne kaldırılmalıdır"],"a":0}
      ]$json$
    ),
    (
      'unity-orta', 'Unity Orta Seviye: Sistemleri Birleştir',
      'Prefab ve veri varlıklarını, durum yönetimini, olayları, arayüzü ve yerel kayıtları birleştirerek büyüyen bir Unity prototipini düzenle.',
      'orta', 'blog', 'ders',
      'Unity Orta 2: Durum Makinesi ve Olaylar',
      'Oyuncu durumlarını açıkça modelle; olayları kullanırken bağımlılıkları, abonelik yaşam döngüsünü ve hata ayıklamayı yönet.',
      'Basit bir durum makinesi ve olay akışı tasarlayarak oyun davranışlarını birbirinden ayrıştırır ve test edilebilir hâle getirir.',
      'alan_becerisi', 2,
      $json$"Bölüm 1 — Durumları görünür kıl\nKarakterin aynı anda menüde, hasar almış, zıplıyor ve oyun dışı olması gibi çelişkili durumlar hata üretir. Durum makinesi, geçerli durum kümesini ve hangi olayın hangi geçişe izin verdiğini açıklar. Örneğin Başlangıç, Oynuyor, Duraklatıldı ve Bitti durumları; duraklatma yalnızca Oynuyor durumundan geçilebilir. Her durumun giriş, güncelleme ve çıkış işlerini belirle. Önce kağıtta geçiş diyagramı çiz; sonra küçük bir sınıf veya enum ile kodla. Durum sayısı arttıkça her olasılığı tek dev bir if bloğunda tutmak zorlaşır.\n\nBölüm 2 — Olaylarla iletişim\nOyuncu canı değiştiğinde arayüzün bunu öğrenmesi için doğrudan UI bileşenini her oyun sınıfına bağlamak yerine bir olay veya açık arayüz kullanabilirsin. Olay göndericisi ne olduğunu bildirir; dinleyiciler kendi sorumluluğundaki tepkiyi verir. Bu gevşek bağlılık kodu daha bağımsızlaştırabilir, fakat olay akışını görünmez hâle getirmek de mümkündür. Olay adlarını açık seç, olayın kim tarafından yayımlandığını ve kimlerin dinlediğini takip et. Sahne kapanırken veya nesne yok edilirken abonelikleri kaldır; aksi hâlde eski nesneye bildirim gitmesi ya da aynı dinleyicinin birden fazla kez çalışması görülebilir.\n\nBölüm 3 — Her yerde global durum kullanma\nTek bir global erişim noktası hızlı görünür, ama zamanla testleri ve sahne geçişlerini zorlaştırabilir. Bir bileşenin hangi servise ihtiyaç duyduğunu Inspector referansı, kurucu bağımlılığı veya açık bir arayüz üzerinden belirt. Sahipliği ve yaşam süresini netleştir: bu nesne sahneyle mi yaşar, oyun boyunca mı? Basit prototipte küçük bir yönetici kabul edilebilir; yeni bir singleton eklemeden önce gerçekten tek örnek gerekip gerekmediğini ve kapatılıp açılınca nasıl davranacağını düşün.\n\nUygulama — Oyun akışını çiz ve dene\nBaşlangıç, Oynuyor, Duraklatıldı ve Bitti durumları için geçiş diyagramı çıkar. Duraklatma sırasında zamanın, arayüzün ve oyuncu girdisinin ne olacağını yaz. Ardından can değişikliği olayını üretip iki dinleyici ekle: biri arayüz metnini güncellesin, diğeri düşük can uyarısı göstersin. Sahne yeniden yüklendiğinde olayın iki kez çalışmadığını doğrula. Her geçişi elle dene ve beklenmeyen geçişi reddet. Resmî Unity 6.7 User Manual: https://docs.unity3d.com/6000.7/Documentation/Manual/index.html"$json$,
      $json$[
        {"q":"Durum makinesinin temel yararı nedir?","o":["Geçerli durumları ve geçişleri açıkça tanımlamak","Her davranışı rastgele çalıştırmak","Bütün kodu tek dosyada toplamak"],"a":0},
        {"q":"Bir durum geçişini kodlamadan önce ne yapmak yararlıdır?","o":["Geçiş diyagramı çizmek","Tüm testleri silmek","Arayüz rengini seçmek"],"a":0},
        {"q":"Olay göndericisi temel olarak ne yapar?","o":["Bir durum değişikliğini veya olayı bildirir","Tüm dinleyicilerin görevini üstlenir","Oyuncu kaydını şifreler"],"a":0},
        {"q":"Olay aboneliği ne zaman kaldırılmalıdır?","o":["Dinleyici nesnenin yaşamı sona ererken","Her bildirimin ortasında rastgele","Asla"],"a":0},
        {"q":"Aboneliği kaldırmamak hangi soruna yol açabilir?","o":["Aynı dinleyicinin tekrar çalışması veya eski nesneye bildirim gitmesi","Sahne başlığının uzaması","Kameranın çözünürlüğü"],"a":0},
        {"q":"Olay akışını izlenebilir tutmak için ne yapılmalıdır?","o":["Gönderen ve dinleyen bileşenler açıkça belirlenmelidir","Olay adları gizlenmelidir","Bütün nesneler global yapılmalıdır"],"a":0},
        {"q":"Her şeyi global singleton yapmak neden sakıncalı olabilir?","o":["Test ve sahne yaşam döngüsünü zorlaştırabilir","Kodun okunmasını daima kolaylaştırır","Her hatayı önler"],"a":0},
        {"q":"Bir bileşenin bağımlılıklarını belirtmek ne sağlar?","o":["Hangi hizmete ihtiyaç duyduğunu görünür kılar","Veriyi otomatik siler","Sahneyi rastgele değiştirir"],"a":0},
        {"q":"Duraklatılmış durumda hangi davranışlar ayrıca düşünülmelidir?","o":["Zaman, arayüz ve oyuncu girdisi","Yalnızca dosya adı","Bilgisayarın duvar kağıdı"],"a":0},
        {"q":"Olay tabanlı küçük örnekte iki kez çalışan bildirim nasıl araştırılır?","o":["Sahne yeniden yükleme ve abonelik yaşam döngüsü test edilir","Olay sistemi tamamen gizlenir","Oyun test edilmeden yayımlanır"],"a":0}
      ]$json$
    ),
    (
      'unity-orta', 'Unity Orta Seviye: Sistemleri Birleştir',
      'Prefab ve veri varlıklarını, durum yönetimini, olayları, arayüzü ve yerel kayıtları birleştirerek büyüyen bir Unity prototipini düzenle.',
      'orta', 'blog', 'ders',
      'Unity Orta 3: Arayüz, Yerel Kayıt ve Test',
      'Arayüz olaylarını, küçük bir yerel kayıt modelini ve sahne geçişi kontrollerini bir prototipte birleştir.',
      'Oyun verisi ile arayüzü ayırır, uygun yerel kayıt yöntemini seçer ve kritik oyun akışlarını tekrarlanabilir biçimde test eder.',
      'alan_becerisi', 3,
      $json$"Bölüm 1 — Arayüz oyun kuralı değildir\nButon, metin ve göstergeler oyuncuya bilgi verir ve eylem başlatır; oyunun kurallarını tek başına belirlememelidir. Örneğin devam butonu oyun yöneticisine devam isteği iletir, zamanın durdurulması ve durum değişimi ise oyun akışının sorumluluğundadır. Uzun açıklamaları kısa parçalara böl, odak sırasını ve klavye kullanımını dene, metin ile arka plan arasında okunabilir kontrast seç. UI olayında hedef nesnenin hâlâ sahnede olup olmadığını kontrol et.\n\nBölüm 2 — Kaydı amaca göre seç\nPlayerPrefs küçük ve hassas olmayan tercihleri, örneğin ses düzeyi gibi ayarları saklamak için düşünülebilir; gizli bilgi, parola veya güvenlik açısından önemli ilerleme için uygun güvenli kasa değildir. Daha fazla alan içeren yerel kayıt için JSON gibi yapılandırılmış biçim kullanılabilir; dosya sürümü, bozuk kayıt ve varsayılan değer konularını ele al. Yerel kayıt dosyası kullanıcı tarafından değiştirilebilir; çevrimiçi rekabet puanını veya doğrulanmış kimlik bilgisini istemcide güvenilir kabul etme. Oyuncu ilerlemesi için hangi verinin gerekli olduğunu asgari tut.\n\nBölüm 3 — Test edilebilir akışlar\nOyun başlangıcı, duraklatma, yeniden başlatma ve sahne değiştirme akışını ayrı ayrı dene. Aynı test adımlarını tekrar uygulayabilmek için ön koşulları yaz: hangi sahne açılır, başlangıç skoru nedir, hangi tuşa basılır ve beklenen sonuç nedir? Saf hesaplama mantığını Unity nesnelerinden ayırabilirsen normal birim testleriyle sınayabilirsin. Unity Test Framework içindeki Edit Mode ve Play Mode testleri farklı yaşam döngülerini sınamaya yardım eder; güncel paket ve kullanım biçimini resmi dokümandan kontrol et.\n\nUygulama — Kayıt ve geri yükleme\nBir prototipte yalnızca ayarlar menüsünün ses tercihini veya oyun içi en yüksek skoru yerel kaydet. Önce verinin biçimini tanımla; kaydı yüklerken dosya yok, sürüm farklı veya veri bozuk olabilir. Bu durumlarda güvenli başlangıç değeri kullan ve hatayı geliştiriciye görünür kıl. Ardından test senaryosu oluştur: yeni kullanıcı, kayıtlı kullanıcı, bozuk kayıt ve yeniden başlatma. Oyuncu e-postası, parola veya başka kişisel bilgi toplama. Resmî Unity 6.7 User Manual: https://docs.unity3d.com/6000.7/Documentation/Manual/index.html"$json$,
      $json$[
        {"q":"Arayüz butonu oyun akışına nasıl bağlanmalıdır?","o":["Sorumlu sisteme açık bir eylem ileterek","Bütün oyun kurallarını kendi içinde saklayarak","Her sahneyi silerek"],"a":0},
        {"q":"UI tasarımında erişilebilirlik için ne kontrol edilir?","o":["Klavye odağı ve metin kontrastı","Yalnızca ikon sayısı","Gizli kodlar"],"a":0},
        {"q":"PlayerPrefs hangi tür veri için uygundur?","o":["Ses düzeyi gibi küçük ve hassas olmayan tercihler","Parola ve gizli kimlik bilgisi","Güvenilir çevrimiçi puan"],"a":0},
        {"q":"İstemcideki yerel kayıt çevrimiçi rekabet puanı için neden güvenilir değildir?","o":["Kullanıcı dosyayı değiştirebilir","Her zaman internete bağlıdır","Hiçbir ayar saklayamaz"],"a":0},
        {"q":"Bozuk veya sürümü farklı kayıt için ne tasarlanmalıdır?","o":["Güvenli başlangıç değeri ve görünür hata davranışı","Hata mesajını tamamen yok etmek","Oyuncu parolasını dosyaya yazmak"],"a":0},
        {"q":"Yerel kayıt dosyası yüklenirken hangi kenar durumlar denenir?","o":["Dosyanın olmaması veya bozuk olması","Sadece başarılı kayıt","Yalnızca buton rengi"],"a":0},
        {"q":"Tekrarlanabilir test adımlarında neler belirtilmelidir?","o":["Ön koşul, işlem ve beklenen sonuç","Sadece geliştiricinin adı","Rastgele adımlar"],"a":0},
        {"q":"Saf hesaplama mantığını Unity nesnelerinden ayırmak neye yardım eder?","o":["Mantığı ayrı birim testleriyle sınamaya","Her testi kaldırmaya","Sahne dosyasını otomatik sıkıştırmaya"],"a":0},
        {"q":"Hassas bilgiler yerel ayarlara kaydedilmeli midir?","o":["Hayır, PlayerPrefs güvenli kasa değildir","Evet, her zaman güvenlidir","Yalnızca dosya adıyla saklanmalıdır"],"a":0},
        {"q":"Oyuncu kaydında hangi veri yaklaşımı uygundur?","o":["Gerekli olan asgari veriyi tutmak","E-posta ve parolayı toplamak","Her girdiyi süresiz saklamak"],"a":0}
      ]$json$
    ),
    (
      'unity-ileri', 'Unity İleri Düzey: Mimari ve Performans',
      'Büyüyen Unity projelerinde modüler mimariyi, ölçüme dayalı optimizasyonu, otomatik testleri ve kontrollü sürüm yayınını uygula.',
      'ileri', 'blog', 'ders',
      'Unity İleri 1: Modüler Mimari ve Sorumluluklar',
      'Bileşen sorumluluklarını, arayüz sözleşmelerini ve bağımlılık yönünü belirleyerek genişletilebilir oyun sistemleri tasarla.',
      'Bir oyun özelliğinin sorumluluklarını ve bağımlılıklarını ayıran modüler tasarım taslağı oluşturur ve değişiklik etkisini değerlendirir.',
      'alan_becerisi', 1,
      $json$"Bölüm 1 — Önce değişim nedenini anla\nİleri düzey mimari, çok sayıda desen eklemek değildir. Bir özelliğin hangi kuralları yürüttüğünü, hangi veriye sahip olduğunu ve hangi değişikliklerin sık beklendiğini belirleyerek başla. Örneğin envanter sistemi eşya tanımlarını, oyuncunun taşıdığı miktarı ve arayüz sunumunu birbirinden ayırabilir. Her sınıfa tek sorumluluk vermek, değişikliği sınırlı alanda tutmaya yardım eder; fakat her satırı ayrı sınıfa bölmek de gezinmeyi zorlaştırır. Modül sınırını kullanım senaryosu, değişim nedeni ve test edilebilirlik üzerinden seç.\n\nBölüm 2 — Arayüz sözleşmesi ve bağımlılık yönü\nBir bileşenin diğerinden istediği davranışı küçük bir arayüzle tanımlayabilirsin. Örneğin ödül veren sistem, belirli bir envanter uygulamasına değil eşya ekleyebilme sözleşmesine bağımlı olur. Böylece testte sahte bir uygulama kullanabilir ve gerçek UI ya da dosya sistemini yüklemeden kuralı sınayabilirsin. Bağımlılık yönünü çiz: oyun kuralı, sahne sunumuna ve platform ayrıntılarına gereksiz yere bağlanmasın. Arayüzleri her sınıf için çoğaltma; yalnızca birden fazla uygulama, izolasyon veya test ihtiyacı varsa ekle.\n\nBölüm 3 — Sahiplik, yaşam süresi ve hata yolları\nServislerin kimin tarafından oluşturulduğunu ve ne zaman yok edildiğini belirle. Sahneye ait ses yöneticisi sahne kapandığında serbest bırakılabilir; oyun oturumu verisi oturumla yaşayabilir. Statik global durum testler arasında sızabilir ve sahne yeniden yüklemelerinde eski referans tutabilir. Her bağımlılığın başarısızlık durumunu düşün: kayıt servisi yoksa kullanıcıya ne gösterilir, ağ isteği başarısızsa tekrar denemek güvenli mi, aynı ödül iki kez işlenebilir mi? Hataları sessizce başarı gibi göstermemek, doğru mimarinin parçasıdır.\n\nUygulama — Bir özelliği modüllere ayır\nÖdül toplama özelliğini çiz: çarpışma algısı, oyun kuralı, envanter güncellemesi, kayıt ve arayüz bildirimi. Her parçanın tek görevi ve kullandığı sözleşmeyi yaz. Ardından envanter olmadan kuralı birim testinde çalıştırmak için basit bir sahte uygulama düşün. Aynı anda hem yeni mimari kurup hem oyunun tümünü değiştirme; küçük bir dikey dilimi taşı, davranışın eskiyle aynı kaldığını test et, sonra genişlet. Resmî Unity 6.7 User Manual: https://docs.unity3d.com/6000.7/Documentation/Manual/index.html"$json$,
      $json$[
        {"q":"İleri düzey mimaride ilk adım ne olmalıdır?","o":["Özelliğin kurallarını, verisini ve değişim nedenini anlamak","Mümkün olan her tasarım desenini eklemek","Her satırı ayrı sınıfa taşımak"],"a":0},
        {"q":"Sınıf sorumluluklarını ayırmak neye yardım eder?","o":["Değişiklik etkisini sınırlı tutmaya","Sınıf sayısını sınırsız artırmaya","Test ihtiyacını yok etmeye"],"a":0},
        {"q":"Arayüz sözleşmesi ne sağlar?","o":["Bağımlı davranışı belirli bir uygulamadan ayırabilir","Her nesneyi global yapar","Bütün hataları otomatik çözer"],"a":0},
        {"q":"Bir arayüzü ne zaman eklemek daha anlamlıdır?","o":["İzolasyon, birden çok uygulama veya test ihtiyacı olduğunda","Her sınıf için zorunlu olarak","Dosya adını değiştirmek için"],"a":0},
        {"q":"Statik global durum hangi riski taşıyabilir?","o":["Testler arasında sızıp eski referans tutmak","Sahne dosyalarını açıklamak","Her zaman hatasız çalışmak"],"a":0},
        {"q":"Bir servis tasarlanırken hangi yaşam döngüsü sorusu sorulur?","o":["Kim oluşturur ve ne zaman yok edilir?","Hangi renkte görünür?","Kaç karakterli adı var?"],"a":0},
        {"q":"Bir modülü sınarken sahte uygulama ne işe yarar?","o":["Gerçek servisi yüklemeden sözleşmeyi taklit eder","Oyunu otomatik yayımlar","Veritabanını siler"],"a":0},
        {"q":"Bir bağımlılık başarısız olduğunda nasıl davranılmalıdır?","o":["Hata görünür olmalı ve güvenli biçimde ele alınmalı","Başarılıymış gibi sessizce sürdürülmeli","Kullanıcıya yanlış sonuç gösterilmeli"],"a":0},
        {"q":"Bir özelliği taşırken hangi uygulama riski azaltır?","o":["Küçük bir dikey dilim taşıyıp eski davranışı test etmek","Bütün oyunu aynı anda yeniden yazmak","Testleri kaldırmak"],"a":0},
        {"q":"Modüler mimarinin amacı nedir?","o":["Değiştirilebilir ve sınanabilir sorumluluklar kurmak","Daha çok klasör üretmek","Uygulamayı gereksiz karmaşıklaştırmak"],"a":0}
      ]$json$
    ),
    (
      'unity-ileri', 'Unity İleri Düzey: Mimari ve Performans',
      'Büyüyen Unity projelerinde modüler mimariyi, ölçüme dayalı optimizasyonu, otomatik testleri ve kontrollü sürüm yayınını uygula.',
      'ileri', 'blog', 'ders',
      'Unity İleri 2: Profilleme ve Performans',
      'CPU, GPU ve bellek darboğazını Profiler ile ölç; sonucu doğrulamadan optimizasyon veya nesne havuzu ekleme.',
      'Profiler verisinden olası darboğazı ayırt eder, tek bir hedefli değişiklik uygular ve performans sonucunu karşılaştırır.',
      'alan_becerisi', 2,
      $json$"Bölüm 1 — Önce ölç, sonra değiştir\nYavaşlık hissi tek başına darboğazın CPU, GPU, bellek, disk veya ağ tarafında olduğunu söylemez. Unity Profiler ile sorunun hangi sahnede, hangi cihazda ve hangi işlem sırasında ortaya çıktığını kaydet. Aynı adımları tekrar uygulayıp ölçümü tekrarlanabilir kıl. CPU zaman çizelgesi, render istatistikleri ve bellek kullanımına bak; cihaz, çözünürlük ve kalite ayarlarını not et. Editor ölçümü gerçek hedef cihazın davranışından farklı olabilir; mümkünse geliştirme build'ini temsilî cihazda da dene.\n\nBölüm 2 — Tek değişkenli optimizasyon\nÖlçümde öne çıkan tek bir pahalı işlem seç ve hangi sonuçla iyileşme sayacağını önceden belirle. Örneğin kare süresi, bellek artışı veya çizim çağrısı sayısı. Ardından bir değişiklik yap ve aynı sahne/cihaz/ayarlarla yeniden ölç. Daha az kod satırı her zaman daha hızlı değildir. Gereksiz fizik sorguları, aşırı sık UI güncellemesi, büyük dokular, pahalı shader'lar ve bellek ayırmaları farklı darboğazlar doğurabilir. Hedef cihazın gerçek kısıtlarını kullan; tek bir masaüstü bilgisayardaki sonuç bütün telefonları temsil etmez.\n\nBölüm 3 — Nesne havuzunu gerekçeyle kullan\nSık oluşturulup yok edilen mermi, parçacık veya görsel efektlerde nesne havuzu, aynı nesneleri yeniden kullanarak bellek ayırma baskısını azaltabilir. Ancak havuz nesnenin durumunu sıfırlamayı gerektirir: hız, görünürlük, çarpışma dinleyicisi, zamanlayıcı ve önceki kullanımdan kalan veriler kontrol edilmelidir. Havuz kapasitesi gereğinden büyükse bellek tüketimi artar; hiç sınır koymamak yeni sorun çıkarabilir. Profiler havuzun fayda sağlayacağını göstermiyorsa daha basit çözümü koru.\n\nUygulama — Önce/sonra raporu\nKısa bir test sahnesi ve sabit adımlar hazırla. Başlangıç profilini kaydet, belirgin bir darboğaz seç, tek değişiklik yap ve aynı koşullarda yeniden ölç. Önce/sonra kare süresi ve bellek grafiğini kaydet; ölçüm farkının tekrarlandığını kontrol et. Sonuç değişmediyse optimizasyonu geri al veya yeni varsayım kur. Kod incelemesinde performans uğruna okunabilirliği azaltmanın maliyetini de belirt. Resmî Unity 6.7 User Manual: https://docs.unity3d.com/6000.7/Documentation/Manual/index.html"$json$,
      $json$[
        {"q":"Performans sorunu gözlendiğinde ilk yaklaşım ne olmalıdır?","o":["Profiler ile darboğazı ölçmek","Rastgele kodu yeniden yazmak","Tüm efektleri silmek"],"a":0},
        {"q":"Profiler ölçümünü karşılaştırılabilir kılmak için ne gerekir?","o":["Aynı adımları ve cihaz koşullarını kullanmak","Her ölçümde farklı sahne açmak","Yalnızca Editor'da bir kez bakmak"],"a":0},
        {"q":"Hedefli optimizasyonda neden tek değişiklik yapılır?","o":["Sonucun hangi değişiklikten geldiğini anlamak için","Kod satırlarını artırmak için","Test ihtiyacını kaldırmak için"],"a":0},
        {"q":"Daha az kod satırı her zaman daha hızlı mıdır?","o":["Hayır, performans ölçümle değerlendirilir","Evet, her zaman","Yalnızca mobilde"],"a":0},
        {"q":"Nesne havuzu hangi durumda yararlı olabilir?","o":["Sık oluşturulup yok edilen nesneler ölçülmüş yük oluşturuyorsa","Her oyun nesnesi için zorunlu olarak","Hiçbir zaman"],"a":0},
        {"q":"Havuza dönen nesnede ne sıfırlanmalıdır?","o":["Önceki kullanımdan kalan durum ve abonelikler","Projenin tamamı","Sahnedeki diğer nesneler"],"a":0},
        {"q":"Editor'da alınan sonuç hedef cihazı her zaman temsil eder mi?","o":["Hayır, hedef cihazda da test gerekebilir","Evet, bütün cihazlar aynıdır","Yalnızca grafik kartı önemlidir"],"a":0},
        {"q":"Optimize etmeden önce hangi hedef belirlenmelidir?","o":["Hangi ölçüm değerinde iyileşme beklendiği","Dosyanın adı","Oyuncunun takma adı"],"a":0},
        {"q":"Bir optimizasyon ölçümde fayda göstermiyorsa ne yapılabilir?","o":["Geri alıp yeni varsayım kurmak","Kanıt olmadan doğru kabul etmek","Bütün testleri kapatmak"],"a":0},
        {"q":"Performans raporunda hangi kanıt yararlıdır?","o":["Aynı koşuldaki önce/sonra ölçüm ve tekrar","Yalnızca geliştiricinin hissi","Sadece kod uzunluğu"],"a":0}
      ]$json$
    ),
    (
      'unity-ileri', 'Unity İleri Düzey: Mimari ve Performans',
      'Büyüyen Unity projelerinde modüler mimariyi, ölçüme dayalı optimizasyonu, otomatik testleri ve kontrollü sürüm yayınını uygula.',
      'ileri', 'blog', 'ders',
      'Unity İleri 3: Test, Build ve Sürümleme',
      'Risk odaklı test planı kur; temiz build, platform ayarları, sürüm notları ve geri dönüş adımlarını kontrol et.',
      'Kritik oyun akışlarına yönelik test ve yayın kontrol listesi hazırlayarak tekrarlanabilir bir build süreci tanımlar.',
      'alan_becerisi', 3,
      $json$"Bölüm 1 — Test katmanlarını planla\nOyun kuralları gibi saf hesaplamaları küçük birim testleriyle; GameObject, fizik ve sahne etkileşimlerini Play Mode testleriyle doğrulayabilirsin. Otomatik testler her kullanıcı deneyimini kapsamaz; gerçek cihazda el ile kontrol, kullanılabilirlik ve performans denemesi de gerekir. Risk tablosu çıkar: ilerleme kaybı, yanlış skor, kilitlenen menü ve farklı çözünürlükte taşan arayüz gibi. En yüksek etkili ve en olası hatalara önce test yaz. Testi hangi veriden başlattığını ve beklenen sonucu açıkça belirt.\n\nBölüm 2 — Tekrarlanabilir build\nSürüm kontrolüne sahne, betik, proje ayarı ve gereken varlıkları dahil et; geçici cache veya kişisel dosyaları ekleme. Build almadan önce temiz bir kopyada projeyi açıp eksik referans ve paket hatalarını kontrol et. Build Settings veya sürüme göre kullanılan güncel build arayüzünde hedef platformu, sahneleri, çözünürlük ve giriş ayarlarını doğrula. Geliştirici bilgisayarında çalışan proje, başka makinede kendiliğinden çalışacağı anlamına gelmez. Hedef kullanıcı cihazında kurulum, ilk açılış, ekran, ses ve çıkış akışını dene.\n\nBölüm 3 — Sürüm, anahtarlar ve geri dönüş\nHer sürüm için neyin değiştiğini, bilinen sorunu ve nasıl test edildiğini kısa notla. Gizli anahtar, kişisel veri veya erişim bilgisi kaynak denetimine eklenmemelidir; Unity istemcisinde gömülü anahtarın kullanıcıdan saklı kalacağı varsayılmaz. Yayın öncesi yedek ve geri dönüş adımı belirle. Veri biçimi veya kayıt uyumluluğu değiştiyse eski kayıtların ne olacağını planla. Sürüm etiketlerini ve build çıktısını ilişkilendir ki hata raporunda hangi sürümün çalıştığı bilinsin.\n\nUygulama — Yayın adayı kontrol listesi\nTemiz bir kopyadan build al, test sahnesini aç, yeni kullanıcı ve kayıtlı kullanıcı akışlarını dene, menü ve sahne geçişlerini kontrol et, hedef cihazda performansa bak. Konsol hatalarını çöz; kalan uyarıları etkisine göre belgeleyip değerlendir. Build dosyasının sürüm notuyla eşleştiğini doğrula. Bir sorun çıkarsa son bilinen iyi sürüme dönüş yolunu dene. Öğrencilerle pilot uygulamaya geçmeden önce okul/kurum izinlerini, veli onamını ve veri minimizasyonunu ayrıca tamamla. Resmî başvuru: Unity 6.7 User Manual, https://docs.unity3d.com/6000.7/Documentation/Manual/index.html"$json$,
      $json$[
        {"q":"Oyun kuralı gibi saf hesaplamalar hangi testle sınanabilir?","o":["Birim testiyle","Yalnızca ekran görüntüsüyle","Hiç test etmeden"],"a":0},
        {"q":"Otomatik testler hangi konuları tek başına kapsamayabilir?","o":["Kullanılabilirlik ve gerçek cihaz deneyimini","Hiçbir hesaplamayı","Sadece dosya adlarını"],"a":0},
        {"q":"Build öncesinde neden temiz kopyada açılış kontrolü yapılır?","o":["Eksik referans ve paket sorunlarını yakalamak için","Kodları otomatik çevirmek için","Kullanıcıları silmek için"],"a":0},
        {"q":"Geliştirici bilgisayarında çalışan projenin başka cihazda çalışacağı kesin midir?","o":["Hayır, hedef cihazda ayrıca test gerekir","Evet, her cihaz aynıdır","Yalnızca internet varsa"],"a":0},
        {"q":"Gizli anahtarlar kaynak denetimine eklenmeli midir?","o":["Hayır, istemcide gömülü anahtar kullanıcıdan gizli kalmaz","Evet, herkese açık tutulmalıdır","Yalnızca dosya adına yazılmalıdır"],"a":0},
        {"q":"Her sürümde kısa yayın notu tutmanın yararı nedir?","o":["Değişiklikleri ve test edilen sürümü izlemek","Kullanıcı şifresini göstermek","Build boyutunu gizlemek"],"a":0},
        {"q":"Risk odaklı test planında ne öncelik alır?","o":["Etkisi ve olasılığı yüksek hatalar","Yalnızca renk seçimi","En az kullanılan dosya adı"],"a":0},
        {"q":"Veri biçimi değiştiğinde hangi konu planlanmalıdır?","o":["Eski kayıtların uyumluluğu","Klavye duvar kağıdı","Sahne adının uzunluğu"],"a":0},
        {"q":"Build dosyasıyla sürüm notunu ilişkilendirmek ne sağlar?","o":["Hata raporundaki sürümü belirlemeyi","Oyun içi skoru artırmayı","Testleri gereksiz kılmayı"],"a":0},
        {"q":"Gerçek öğrencilerle pilot öncesi hangi konu ayrıca tamamlanmalıdır?","o":["Kurum izni, veli onamı ve veri minimizasyonu","Yalnızca yeni ikon","Sınırsız kişisel veri toplama"],"a":0}
      ]$json$
    )
  ) as item(
    learning_path_slug, learning_path_title, learning_path_summary, learning_path_level,
    content_type, cat, title, summary, learning_outcome, framework_focus,
    learning_path_order, body, questions
  )
  on conflict (title) where author_display_name = 'EduBot'
  do update set
    author_id = excluded.author_id,
    type = excluded.type,
    cat = excluded.cat,
    summary = excluded.summary,
    body = excluded.body,
    questions = excluded.questions,
    status = excluded.status,
    learning_outcome = excluded.learning_outcome,
    framework_focus = excluded.framework_focus,
    learning_path_slug = excluded.learning_path_slug,
    learning_path_title = excluded.learning_path_title,
    learning_path_summary = excluded.learning_path_summary,
    learning_path_level = excluded.learning_path_level,
    learning_path_order = excluded.learning_path_order;

  if (select count(*) from public.contents
      where author_display_name = 'EduBot'
        and learning_path_slug in ('hizli-okuma','basketbol-baslangic','unity-baslangic','unity-orta','unity-ileri')) <> 15
     or exists (
       select 1 from public.contents
       where author_display_name = 'EduBot'
         and learning_path_slug in ('hizli-okuma','basketbol-baslangic','unity-baslangic','unity-orta','unity-ileri')
         and (jsonb_array_length(questions) <> 10 or learning_outcome is null or framework_focus is null)
     )
     or exists (
       select learning_path_slug from public.contents
       where author_display_name = 'EduBot'
         and learning_path_slug in ('hizli-okuma','basketbol-baslangic','unity-baslangic','unity-orta','unity-ileri')
       group by learning_path_slug having count(*) <> 3
     ) then
    raise exception 'EduBot kurs doğrulaması başarısız oldu; transaction geri alındı.';
  end if;
end
$seed$;

commit;
