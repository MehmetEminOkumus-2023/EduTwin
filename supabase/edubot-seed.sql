-- Existing databases must run moderator-youtube-migration.sql before this seed.
do $preflight$
begin
  if to_regclass('public.reserved_nicks') is null
     or to_regclass('public.contents_edubot_title_unique') is null
     or not exists (
       select 1 from information_schema.columns
       where table_schema = 'public'
         and table_name = 'contents'
         and column_name in ('author_display_name','image_url','image_alt','image_credit','youtube_video_id')
       group by table_schema, table_name
       having count(distinct column_name) = 5
     ) then
    raise exception 'Önce moderator-youtube-migration.sql dosyasını çalıştırın.';
  end if;
end
$preflight$;

begin;

do $seed$
declare
  publisher_id uuid;
begin
  if exists (select 1 from public.profiles where lower(nick) = 'edubot') then
    raise exception 'EduBot takma adı zaten bir profile ait; içerikler yüklenmedi.';
  end if;

  select id into publisher_id
  from public.profiles
  where role = 'moderator' and status = 'onaylı'
  order by req_at
  limit 1;

  if publisher_id is null then
    raise exception 'EduBot içeriklerini eklemek için onaylı bir moderatör hesabı gerekli.';
  end if;

  insert into public.reserved_nicks(nick, reason)
  values ('edubot', 'Akif persona; EduTwin AI content account')
  on conflict (nick) do nothing;

  insert into public.contents (
    author_id, author_display_name, type, cat, title, summary, body, questions, status,
    youtube_video_id, image_url, image_alt, image_credit
  )
  select
    publisher_id, 'EduBot', item.content_type, item.cat, item.title, item.summary,
    item.body::jsonb, item.questions::jsonb, 'onaylı',
    item.youtube_video_id, item.image_url, item.image_alt, item.image_credit
  from (values
    (
      'test', 'ders', 'Yüzde ve kesir mini testi',
      'Yüzdeyi kesre, kesri yüzdeye çevir ve günlük hesapları çöz.',
      null, 'assets/lessons/percent.svg', 'Yüzde yüzlük tabloda dörtte birin işaretlenmesi',
      'EduTwin için hazırlanmış özgün şema',
      $json$"Yüzde, bir bütünün yüz eş parçaya bölünmüş hâlidir. %25 = 25/100 = 1/4 olduğundan yüzde, kesir ve ondalık gösterim aynı oranı farklı biçimlerde anlatır.\n\nBir sayının yüzdesini bulmak için sayıyı yüzde oranının ondalık gösterimiyle çarp: 80'in %25'i = 80 × 0,25 = 20. Sonucun yaklaşık büyüklüğünü kontrol et; %25, sayının dörtte biridir.\n\nKesri yüzdeye çevirmek için payı paydaya bölüp 100 ile çarp. Örneğin 3/4 = 0,75 ve 0,75 × 100 = %75. Yüzdeyi kesre çevirirken 100 paydasını kullanıp kesri sadeleştir.\n\nİndirim ve artış sorularında yüzdeyi hangi miktara uyguladığını belirle. %10 indirim, başlangıç fiyatının onda birini azaltır; yeni fiyatı bulmak için indirim miktarını başlangıç fiyatından çıkar.\n\nYaygın hata, %25'i 25 ile çarpmaktır. Yüzdeyi işlemde kullanırken 25/100 veya 0,25 biçimine dönüştür. %50 yarım, %10 onda bir olduğundan tahmin kontrolü yapabilirsin."$json$,
      $json$[
        {"q":"80 sayısının %25'i kaçtır?","o":["20","25","40"],"a":0},
        {"q":"3/4 kesrinin ondalık gösterimi hangisidir?","o":["0,34","0,75","1,25"],"a":1},
        {"q":"250'nin %10'u kaçtır?","o":["2,5","25","250"],"a":1},
        {"q":"0,6 sayısı yüzde olarak nasıl yazılır?","o":["%6","%60","%600"],"a":1},
        {"q":"2/5 kesrinin yüzde karşılığı nedir?","o":["%20","%40","%50"],"a":1},
        {"q":"120'nin %25'i kaçtır?","o":["30","25","40"],"a":0},
        {"q":"Bir ürün 200 TL iken %10 indirim yapılırsa indirim miktarı kaç TL'dir?","o":["20 TL","10 TL","40 TL"],"a":0},
        {"q":"0,35 ondalık sayısının yüzde karşılığı nedir?","o":["%3,5","%35","%350"],"a":1},
        {"q":"1/5 kesrinin yüzde karşılığı nedir?","o":["%5","%20","%50"],"a":1},
        {"q":"Bir sayının %50'si hangi kesre eşittir?","o":["1/2","1/5","2/3"],"a":0}
      ]$json$
    ),
    (
      'test', 'ders', 'Fen: Isı, sıcaklık ve hâl değişimi',
      'Isı alışverişi, sıcaklık ve hâl değişimi kavramlarını pekiştir.',
      null, 'assets/lessons/heat-transfer.svg', 'Sıcak cisimden soğuk cisme doğru ısı aktarımını gösteren şema',
      'EduTwin için hazırlanmış özgün şema',
      $json$"Isı, sıcaklık farkı nedeniyle bir cisimden diğerine aktarılan enerjidir; kendiliğinden daha sıcak olandan daha soğuk olana geçer. Sıcaklık ise bir cismin ne kadar sıcak veya soğuk olduğunu gösteren ölçümdür ve termometreyle ölçülür.\n\nIsı iletimi temasla, taşınım akışkanların hareketiyle, ışınım ise elektromanyetik dalgalarla gerçekleşebilir. Güneş'in Dünya'yı ısıtması ışınıma örnektir. Bu aktarım yolları günlük olayları açıklamak için kullanılır.\n\nErime ve donma fiziksel hâl değişimleridir; maddenin kimliği değişmez. Erime sırasında madde çevresinden enerji alır, donma sırasında çevresine enerji verir. Saf maddelerde hâl değişimi belirli basınç koşullarında belirli sıcaklıklarda gerçekleşir.\n\nBuharlaşma sıvının yüzeyinde farklı sıcaklıklarda olabilir. Kaynama ise sıvının her yerinde kabarcıkların oluştuğu ve belirli koşullardaki kaynama sıcaklığına ulaşıldığı süreçtir.\n\nSıcaklık ve ısıyı karıştırma: sıcaklık dereceyle ölçülür; ısı enerji aktarımıdır. Bir maddenin aldığı ısı miktarı kütleye, madde türüne ve sıcaklık değişimine bağlı olabilir."$json$,
      $json$[
        {"q":"Isı kendiliğinden hangi yönde aktarılır?","o":["Soğuktan sıcağa","Sıcaktan soğuğa","Her zaman aşağıya"],"a":1},
        {"q":"Sıcaklık neyle ilişkilidir?","o":["Taneciklerin ortalama hareket enerjisiyle","Maddenin renginin koyuluğuyla","Kabın biçimiyle"],"a":0},
        {"q":"Buzun erimesi hangi tür değişimdir?","o":["Kimyasal değişim","Fiziksel hâl değişimi","Yanma"],"a":1},
        {"q":"Erime sırasında madde genellikle ne yapar?","o":["Çevresinden enerji alır","Enerjiyi yok eder","Kütlesini tamamen kaybeder"],"a":0},
        {"q":"Buharlaşma nerede gerçekleşebilir?","o":["Yalnızca sıvının içinde","Sıvının yüzeyinde, kaynama sıcaklığının altında da","Yalnızca 0 °C'de"],"a":1},
        {"q":"Standart basınçta su yaklaşık kaç °C'de kaynar?","o":["0 °C","50 °C","100 °C"],"a":2},
        {"q":"Erime sırasında taneciklerin düzeni nasıl değişir?","o":["Katı düzeni gevşeyip sıvı hâle geçer","Madde yok olur","Atomlar başka elemente dönüşür"],"a":0},
        {"q":"Buharlaşma için aşağıdakilerden hangisi doğrudur?","o":["Yalnızca kaynama noktasında olur","Sıvının yüzeyinde farklı sıcaklıklarda olabilir","Yalnızca katılarda gerçekleşir"],"a":1},
        {"q":"Sıcaklığı ölçmek için hangi araç kullanılır?","o":["Termometre","Dinamometre","Kronometre"],"a":0},
        {"q":"Isı ile sıcaklık arasındaki temel fark nedir?","o":["Isı aktarılan enerjidir; sıcaklık ölçülen bir büyüklüktür","İkisi tamamen aynı kavramdır","Sıcaklık yalnızca katılarda bulunur"],"a":0}
      ]$json$
    ),
    (
      'video', 'ders', 'EduBot video dersi: Denklem çözme',
      'Denklem terazisi benzetmesiyle birinci derece denklemleri adım adım çöz.',
      null, 'assets/lessons/equation-balance.svg', 'Dengede duran terazide bir kefede x + 5, diğer kefede 12',
      'EduTwin için hazırlanmış özgün şema',
      $json$[
        "Merhaba, ben Akif karakteriyle anlatım yapan EduBot: yapay zekâ öğrenme yardımcısı. Bu ders metin ve slayt akışıdır; gerçek video kaydı değildir.",
        "1. adım — Amaç: x + 5 = 12 denkleminde x'i yalnız bırakacağız. Denklem terazisi gibi iki taraf dengede kalmalıdır.",
        "2. adım — x'in yanındaki +5'i kaldırmak için iki taraftan da 5 çıkar: x + 5 − 5 = 12 − 5.",
        "3. adım — Sadeleştir: x = 7. Eşitliğin iki tarafına aynı işlemi uyguladık.",
        "Kontrol — 7 + 5 = 12. Eşitlik doğru olduğundan çözümümüz tutarlı.",
        "Bir örnek daha: 2x = 14 ise iki tarafı 2'ye böl ve x = 7 sonucunu bul. Her adımda dengeyi koru.",
        "Denklemi çözerken önce bilinmeyenin yanındaki toplama veya çıkarma işlemini tersine çevir.",
        "Katsayı varsa iki tarafı aynı katsayıya böl. Eşitliğin yalnızca bir tarafını değiştirmek doğru değildir.",
        "Parantez varsa dağıtma özelliğini kullan: 2(x + 3) = 2x + 6.",
        "Son adımda bulduğun değeri ilk denklemde yerine koyup sonucu kontrol et."
      ]$json$,
      $json$[
        {"q":"x + 5 = 12 denkleminde ilk olarak hangi işlem yapılır?","o":["İki taraftan 5 çıkarmak","İki tarafa 5 eklemek","Sadece sol tarafı 5'e bölmek"],"a":0},
        {"q":"Denklemin dengede kalması için yapılan işlem nasıl uygulanır?","o":["Yalnızca x'in olduğu tarafa","Eşitliğin iki tarafına da","İşlem uygulanmaz"],"a":1},
        {"q":"x + 5 = 12 denkleminin çözümü nedir?","o":["x = 5","x = 7","x = 17"],"a":1},
        {"q":"2x = 14 denkleminde x'i bulmak için ne yapılır?","o":["İki tarafı 2'ye bölmek","İki tarafa 2 eklemek","14'ten 2 çıkarmak"],"a":0},
        {"q":"x = 7 sonucunu x + 5 = 12 içinde kontrol edince ne bulunur?","o":["7 + 5 = 12","7 − 5 = 12","7 × 5 = 12"],"a":0},
        {"q":"Bir denklemde eşitliğin bir tarafına 3 eklenirse dengeyi korumak için ne yapılır?","o":["Diğer taraftan 3 çıkarılır","Diğer tarafa da 3 eklenir","Hiçbir işlem yapılmaz"],"a":1},
        {"q":"x − 6 = 8 denkleminin çözümü nedir?","o":["x = 2","x = 14","x = 48"],"a":1},
        {"q":"5x = 35 ise x kaçtır?","o":["7","30","40"],"a":0},
        {"q":"3x + 2 = 14 denkleminde önce hangi işlem yapılır?","o":["İki taraftan 2 çıkarılır","İki tarafa 2 eklenir","Yalnızca 3'e bölünür"],"a":0},
        {"q":"Çözümün doğruluğu nasıl kontrol edilir?","o":["Sonuç ilk denklemde yerine yazılır","Soru tekrar okunmadan bırakılır","Yalnızca işlem sayısı sayılır"],"a":0}
      ]$json$
    ),
    (
      'video', 'ders', 'EduBot video dersi: Fotosentez',
      'Bitkilerin ışık enerjisini kullanarak besin üretme sürecini öğren.',
      'sQK3Yr4Sc_k', 'assets/lessons/photosynthesis.svg', 'Işık alan bir bitki yaprağı ve fotosentez denklemi',
      'EduTwin şeması; video: CrashCourse, Photosynthesis: Crash Course Biology #8 (İngilizce)',
      $json$[
        "Bu içerik EduBot tarafından hazırlanmış yapay zekâ destekli, slayt biçimli bir derstir. Ek oynatıcıdaki CrashCourse videosu İngilizcedir ve tamamlayıcı kaynak olarak eklenmiştir.",
        "Fotosentez çoğunlukla yaprak hücrelerindeki kloroplastlarda gerçekleşir. Klorofil ışık enerjisinin yakalanmasına yardımcı olur.",
        "Bitki kökleriyle su alır; yapraklardaki gözeneklerden karbondioksit içeri girer.",
        "Işık enerjisi kullanılarak su ve karbondioksitten glikoz üretilir. Oksijen de ürün olarak açığa çıkar.",
        "Basitleştirilmiş denklem: karbondioksit + su + ışık enerjisi → glikoz + oksijen.",
        "Fotosentez, bitkilerin büyümesi için besin sağlar ve atmosferdeki oksijen döngüsüne katkıda bulunur.",
        "Fotosentez hızı ışık, su, karbondioksit ve sıcaklık gibi koşullardan etkilenebilir.",
        "Bitkiler de hücresel solunum yapar; fotosentez ve solunum farklı süreçlerdir.",
        "Kloroplast şeması kavramları gösterir; gerçek hücre yapısı mikroskopta üç boyutludur.",
        "Gözlem yaparken bir değişkeni değiştirmek ve diğer koşulları sabit tutmak karşılaştırmayı kolaylaştırır."
      ]$json$,
      $json$[
        {"q":"Fotosentez çoğunlukla bitki hücresinin hangi yapısında gerçekleşir?","o":["Kloroplast","Ribozom","Hücre duvarı"],"a":0},
        {"q":"Klorofilin temel rolü nedir?","o":["Kökten su taşımak","Işık enerjisinin yakalanmasına yardımcı olmak","Tohum oluşturmak"],"a":1},
        {"q":"Yaprak gözeneklerinden fotosentez için hangi gaz alınır?","o":["Helyum","Karbondioksit","Azotun tamamı"],"a":1},
        {"q":"Fotosentez sırasında açığa çıkan gaz hangisidir?","o":["Metan","Oksijen","Hidrojen"],"a":1},
        {"q":"Fotosentezde kullanılan enerji kaynağı nedir?","o":["Ses","Işık","Toprak rengi"],"a":1},
        {"q":"Fotosentezde üretilen temel şeker hangisidir?","o":["Laktoz","Glikoz","Nişasta doğrudan"],"a":1},
        {"q":"Fotosentez için su bitkiye çoğunlukla nereden gelir?","o":["Köklerden","Çiçek renginden","Havadaki oksijenden"],"a":0},
        {"q":"Fotosentez hızını etkileyebilecek etken hangisidir?","o":["Işık miktarı","Yaprağın adı","Saksının biçimi tek başına"],"a":0},
        {"q":"Bitkiler fotosentez dışında hangi süreci de gerçekleştirir?","o":["Hücresel solunum","Yalnızca donma","Ses üretimi"],"a":0},
        {"q":"Basit bir bitki gözleminde karşılaştırmayı güçlendirmek için ne yapılır?","o":["Her gün koşulları rastgele değiştirmek","Ölçüm saatini ve yöntemi tutarlı tutmak","Sonuçları kaydetmemek"],"a":1}
      ]$json$
    ),
    (
      'video', 'kisisel', 'EduBot vlog senaryosu: 25 dakikalık odak oturumu',
      'Bir çalışma oturumunu küçük hedefler, kısa tekrar ve planlı molayla düzenle.',
      null, 'assets/lessons/pomodoro.svg', '25 dakikalık odak ve 5 dakikalık mola döngüsünü gösteren saat',
      'EduTwin için hazırlanmış özgün şema',
      $json$[
        "EduBot'tan çalışma günlüğü: Bu, gerçek bir kişinin çektiği vlog değil; yapay zekâ tarafından yazılmış bir anlatım senaryosudur.",
        "Başlangıç — Bugünkü hedefim tek bir konu başlığını anlamak. Telefon bildirimlerini kapatıp gerekli kaynakları masaya koyuyorum.",
        "İlk 5 dakika — Önce bildiklerimi hatırlıyor ve takıldığım noktaları bir kâğıda yazıyorum.",
        "Sonraki 15 dakika — Tek bir göreve odaklanıyorum; anlamadığım yerde kısa not alıp örneğe dönüyorum.",
        "Son 5 dakika — Notları kapatıp öğrendiğimi kendi cümlelerimle özetliyor ve bir kontrol sorusu çözüyorum.",
        "Oturum bitince kısa bir mola veriyorum. Sonraki oturum için yalnızca bir küçük hedef belirliyorum.",
        "Hedefim ölçülebilir: örneğin iki problem çözüp çözümleri kontrol etmek.",
        "Dikkatimi dağıtan işi bir kenara not edip planlı molada değerlendireceğim.",
        "Dört odak turundan sonra daha uzun bir mola vermek iyi olabilir; süre kişiye göre değişir.",
        "Yöntem işe yaramazsa odak ve mola sürelerini ihtiyacıma göre ayarlayabilirim."
      ]$json$,
      $json$[
        {"q":"Oturuma başlamadan önce hedef nasıl seçiliyor?","o":["Bir günde bütün dersleri bitirme hedefi","Tek ve küçük bir konu hedefi","Hedef belirlemeden başlamak"],"a":1},
        {"q":"Odak süresince dikkati korumak için ne yapılır?","o":["Aynı anda çok iş açılır","Telefon sürekli kontrol edilir","Bildirimler kapatılır"],"a":2},
        {"q":"Oturumun ilk 5 dakikasında ne yapılır?","o":["Uzun mola verilir","Ön bilgiler hatırlanıp sorular not edilir","Yeni konu ezberlenir"],"a":1},
        {"q":"Son 5 dakikanın amacı nedir?","o":["Yeni bir üniteye geçmek","Çalışmayı plansızca uzatmak","Öğrenileni özetleyip kontrol sorusu çözmek"],"a":2},
        {"q":"Bir oturumda aynı anda kaç ana göreve odaklanmak öneriliyor?","o":["Bir","Beş","Sınırsız"],"a":0},
        {"q":"Oturum bitince sonraki adım nedir?","o":["Hiç ara vermeden saatlerce devam","Kısa mola ve yeni küçük hedef","Öğrenilenleri tamamen silmek"],"a":1},
        {"q":"Ölçülebilir bir çalışma hedefi hangisidir?","o":["Biraz fen çalışmak","İki problem çözüp kontrol etmek","Bütün konuları bugün bitirmek"],"a":1},
        {"q":"Dikkat dağıtan başka bir görev akla gelirse ne yapılabilir?","o":["Hemen mevcut işi bırakmak","Kısa not alıp ana göreve dönmek","Çalışmayı bırakmak"],"a":1},
        {"q":"Dört odak turundan sonra mola nasıl planlanır?","o":["İhtiyaca göre daha uzun mola verilebilir","Mola yasaktır","Kesinlikle yeni işe başlanır"],"a":0},
        {"q":"Pomodoro süreleri herkes için değişmez midir?","o":["Evet, mutlaka 25 dakika olmalı","Hayır, ihtiyaca göre uyarlanabilir","Hayır, mola yapılmamalı"],"a":1}
      ]$json$
    ),
    (
      'video', 'ders', 'EduBot vlog senaryosu: Yaprak gözlem günlüğü',
      'Basit ve güvenli bir gözlem planıyla bitki gelişimini bilimsel biçimde kaydet.',
      null, 'assets/lessons/photosynthesis.svg', 'Yaprak ve ışığı gösteren bitki şeması',
      'EduTwin için hazırlanmış özgün şema',
      $json$[
        "Bu EduBot vlog senaryosu yapay zekâ üretimidir; gerçek saha çekimi değildir. Gözlem için yalnızca evde bulunan, zararsız bir bitki kullan.",
        "Gün 1 — Bir bitki seç, bulunduğu yeri ve ışık koşulunu not et. Bitkiyi koparma veya tadına bakma.",
        "Her gün aynı saatte gözlemle: yaprak sayısı, yaklaşık boy ve yaprakların görünümünü yaz.",
        "Gözlem koşullarını mümkün olduğunca sabit tut. Sulama gerekiyorsa bitkinin olağan bakımını sürdür ve miktarı not et.",
        "Bir hafta sonunda kayıtları karşılaştır. Tek gözlemden neden-sonuç sonucu çıkarma; farklı etkenler sonucu değiştirebilir.",
        "Sonuç — Tarihli notlar, ölçüm yöntemi ve gözlem sınırları paylaşılırsa başka biri çalışmayı daha iyi anlayabilir.",
        "Gözlem sorusu belirle: örneğin yaprak sayısı bir hafta içinde değişiyor mu?",
        "Boy ölçümünü aynı araç ve başlangıç noktasıyla yap; yaklaşık değer olduğunu kayda geçir.",
        "Işık koşulu, sulama ve ortam sıcaklığı gibi olası etkenleri not et.",
        "Sonuçlarını paylaşırken gözlem ile tahmini birbirinden ayır; tek bitkiden genelleme yapma."
      ]$json$,
      $json$[
        {"q":"Bilimsel gözlemde neden aynı saatte kayıt yapmak yararlıdır?","o":["Bitkiyi daha hızlı büyütmek için","Karşılaştırmayı tutarlı kılmak için","Ölçümleri gizlemek için"],"a":1},
        {"q":"Gözlem yaparken bitkiyle ilgili hangi yaklaşım uygundur?","o":["Bitkiyi koparıp tatmak","Bilinmeyen maddeler eklemek","Zararsız bitkiyi gözleyip not almak"],"a":2},
        {"q":"Gözlem koşullarını sabit tutmak ne sağlar?","o":["Her sonucu kesin kanıtlar","Değişkenleri karşılaştırmayı kolaylaştırır","Ölçüm gereksinimini kaldırır"],"a":1},
        {"q":"Sulama yapılırsa ne kaydedilmelidir?","o":["Yalnızca hava durumu","Hiçbir şey","Sulama bilgisi ve yaklaşık miktarı"],"a":2},
        {"q":"Tek bir gözlemden güçlü neden-sonuç sonucu çıkarılmalı mı?","o":["Hayır, başka etkenler de olabilir","Evet, her zaman","Yalnızca yaprak rengi değişirse"],"a":0},
        {"q":"Bir gözlem kaydını anlaşılır kılan unsurlardan biri hangisidir?","o":["Kayıtların saklanmaması","Tarihli notlar ve ölçüm yöntemi","Yöntemin açıklanmaması"],"a":1},
        {"q":"Günlük ölçümlerde hangi yöntem daha tutarlıdır?","o":["Her gün farklı araç kullanmak","Aynı araç ve başlangıç noktasını kullanmak","Ölçüm yapmadan tahmin etmek"],"a":1},
        {"q":"Bitki gözleminde hangi değişkenleri not etmek yararlıdır?","o":["Işık ve sulama koşullarını","Yalnızca gözlemcinin adını","Rastgele seçilen sayıları"],"a":0},
        {"q":"Bir bitkiden elde edilen sonuç tüm bitkilere genellenebilir mi?","o":["Evet, tek gözlem kesin kanıttır","Hayır, örnek ve etkenler sınırlıdır","Evet, kayıt tutmaya gerek yoktur"],"a":1},
        {"q":"Gözlem raporunda tahmin ve ölçüm nasıl sunulmalıdır?","o":["Birbirinden ayrılarak","Karıştırılarak","Yalnızca tahmin yazılarak"],"a":0}
      ]$json$
    )
  ) as item(content_type, cat, title, summary, youtube_video_id, image_url, image_alt, image_credit, body, questions)
  where true
  on conflict (title) where (author_display_name = 'EduBot')
  do update set
    author_id = excluded.author_id,
    type = excluded.type,
    cat = excluded.cat,
    summary = excluded.summary,
    body = excluded.body,
    questions = excluded.questions,
    status = excluded.status,
    youtube_video_id = excluded.youtube_video_id,
    image_url = excluded.image_url,
    image_alt = excluded.image_alt,
    image_credit = excluded.image_credit;
end
$seed$;

commit;
