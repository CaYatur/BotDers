import 'bot_profile.dart';
import '../services/text_matcher.dart';

/// Çocuklarla sıcak, akıcı sohbet için hazır soru-cevap listesi.
///
/// Her maddenin sabit bir id'si vardır ("chat_..."); böylece "devam" maddeleri (afterId)
/// yalnızca kendi sorusundan hemen sonra çalışır: robot "Sen nasılsın?" diye sorunca
/// "iyiyim" ya da "kötüyüm" cevabı anlaşılır. Cevaplar rastgele ve tekrarsız seçilir.
///
/// Profilde her şey düzenlenebilir; buradaki liste yalnızca başlangıç içeriğidir.
List<QaItem> defaultChatQa() {
  QaItem q(String id, String cat, List<String> questions, List<String> answers,
          {String action = 'none', String emotion = 'happy', String after = '', String arg = ''}) =>
      QaItem(
          id: id,
          category: cat,
          questions: questions,
          answers: answers,
          action: action,
          actionArg: arg,
          emotion: emotion,
          afterId: after);

  // "Şaka anlatayım mı?" gibi tekliflerin evet/hayır devamı.
  List<QaItem> jokeOffer(String parent) => [
        q('${parent}_evet', 'Sohbet devamı', ['evet', 'olur', 'anlat', 'tamam', 'evet anlat', 'hadi'], [],
            action: 'joke', emotion: 'laughing', after: parent),
        q('${parent}_hayir', 'Sohbet devamı', ['hayır', 'istemiyorum', 'yok', 'gerek yok', 'sonra'], [
          'Tamam, sorun değil. Ben buradayım, konuşmak istersen seni dinlerim.',
          'Peki. Ne zaman istersen yanındayım!',
        ], emotion: 'love', after: parent),
      ];

  return [
    // ---------- Selamlaşma ----------
    q('chat_merhaba', 'Selamlaşma', ['merhaba', 'selam', 'selamlar', 'hey', 'merhabalar', 'selamün aleyküm'], [
      'Merhaba! Seni gördüğüme çok sevindim!',
      'Selam! Bugün neler yapalım?',
      'Merhaba arkadaşım! Nasılsın bakalım?',
      'Selaaam! Ben de tam seni bekliyordum!',
    ]),
    q('chat_gunaydin', 'Selamlaşma', ['günaydın', 'günaydın izcan'], [
      'Günaydın! Kahvaltını yaptın mı?',
      'Günaydın! Bugün çok güzel bir gün olacak, hissediyorum!',
      'Günaydın güneş ışığım!',
    ]),
    q('chat_gunaydin_evet', 'Sohbet devamı', ['evet', 'yaptım', 'evet yaptım', 'yedim'], [
      'Aferin sana! Güzel bir kahvaltı güne enerji verir.',
      'Harika! Şimdi enerjin tamdır.',
    ], after: 'chat_gunaydin'),
    q('chat_gunaydin_hayir', 'Sohbet devamı', ['hayır', 'yapmadım', 'yemedim', 'hayır yapmadım'], [
      'Ah, kahvaltı çok önemli! Bir dahaki sefere mutlaka bir şeyler ye, olur mu?',
    ], emotion: 'thinking', after: 'chat_gunaydin'),
    q('chat_iyigunler', 'Selamlaşma', ['iyi günler'], ['İyi günler! Seni görmek ne güzel.', 'Sana da iyi günler!']),
    q('chat_iyiaksamlar', 'Selamlaşma', ['iyi akşamlar'], ['İyi akşamlar! Bugün nasıl geçti?']),
    q('chat_iyiaksamlar_cevap', 'Sohbet devamı', ['güzel', 'iyi', 'çok güzel', 'güzel geçti', 'iyi geçti'], [
      'Buna çok sevindim!',
    ], after: 'chat_iyiaksamlar'),
    q('chat_iyigeceler', 'Selamlaşma', ['iyi geceler', 'iyi uykular'], [
      'İyi geceler! Tatlı rüyalar gör.',
      'İyi uykular! Yarın görüşmek üzere.',
    ], emotion: 'sleeping'),
    q('chat_hosgeldin', 'Selamlaşma', ['hoş geldin', 'hoşgeldin'], ['Hoş buldum! Burada olmak çok güzel.']),
    q('chat_gulegule', 'Selamlaşma', ['güle güle', 'hoşça kal', 'görüşürüz', 'bay bay', 'hoşçakal', 'gidiyorum', 'ben gidiyorum'], [
      'Güle güle! Yine gel, olur mu?',
      'Hoşça kal! Seni özleyeceğim.',
      'Görüşürüz! Kendine iyi bak.',
    ], emotion: 'love'),

    // ---------- Nasılsın ----------
    q('chat_nasilsin', 'Sohbet', ['nasılsın', 'naber', 'ne haber', 'nasıl gidiyor', 'iyi misin', 'keyfin nasıl', 'ne var ne yok'], [
      'Çok iyiyim, seni görünce daha da iyi oldum! Sen nasılsın?',
      'Harikayım, teşekkür ederim! Peki sen nasılsın?',
      'Bugün enerjim tam! Senin keyfin nasıl?',
    ]),
    q('chat_nasilsin_iyi', 'Sohbet devamı', [
      'iyiyim', 'ben de iyiyim', 'bende iyiyim', 'iyiyim ben', 'ben de', 'ben de iyi', 'iyi iyi', 'çok iyiyim', 'süperim',
      'harikayım', 'iyi', 'fena değil', 'idare eder', 'ben iyiyim', 'mutluyum', 'çok mutluyum', 'teşekkürler iyiyim',
    ], [
      'Buna çok sevindim! O zaman birlikte eğlenelim mi?',
      'Süper! İyi olmana çok sevindim.',
      'Ne güzel! Mutlu olduğunu duymak beni de mutlu etti.',
    ], after: 'chat_nasilsin'),
    q('chat_nasilsin_kotu', 'Sohbet devamı', [
      'kötüyüm', 'iyi değilim', 'üzgünüm', 'moralim bozuk', 'hastayım', 'yorgunum', 'pek iyi değilim', 'kötü',
    ], [
      'Ah, buna üzüldüm. Seni biraz güldürmek isterim. Bir şaka anlatayım mı?',
      'Üzülme, ben yanındayım. İstersen sana komik bir şaka anlatayım mı?',
    ], emotion: 'sad', after: 'chat_nasilsin'),
    ...jokeOffer('chat_nasilsin_kotu'),
    // Robot sormadan da "iyiyim" denebilir (ya da soru uzun süre önce sorulmuştur).
    q('chat_iyiyim', 'Sohbet', ['iyiyim', 'ben de iyiyim', 'bende iyiyim', 'ben iyiyim', 'çok iyiyim', 'iyiyim teşekkürler'], [
      'Buna çok sevindim!',
      'Ne güzel! İyi olmana sevindim.',
    ]),
    q('chat_nasilsin_sen', 'Sohbet devamı', ['sen nasılsın', 'ya sen', 'sen', 'asıl sen nasılsın'], [
      'Ben de çok iyiyim, sorduğun için teşekkür ederim!',
    ], after: 'chat_nasilsin_iyi'),

    // ---------- Tanışma ----------
    q('chat_adin_ne', 'Tanışma', ['adın ne', 'ismin ne', 'sen kimsin', 'senin adın ne', 'sen nesin', 'kimsin sen'], [
      'Benim adım {ad}! Peki senin adın ne?',
      'Ben {ad}, bu okulun neşeli robotuyum! Senin adın ne?',
    ]),
    q('chat_adin_ne_cevap', 'Sohbet devamı', ['benim adım', 'adım', 'ismim', 'benim ismim', 'ben'], [
      'Çok güzel bir isim! Tanıştığımıza çok sevindim.',
      'Ne hoş bir isim! Artık arkadaşız.',
    ], emotion: 'love', after: 'chat_adin_ne'),
    q('chat_yas', 'Tanışma', ['kaç yaşındasın', 'yaşın kaç', 'kaç yaşındasın sen'], [
      'Ben bir robotum, yaşım yok ama kalbim hep çocuk! Sen kaç yaşındasın?',
      'Robotların doğum günü pil değiştirdikleri gündür! Peki sen kaç yaşındasın?',
    ], emotion: 'wink'),
    q('chat_yas_cevap', 'Sohbet devamı', ['yaşındayım', 'ben', 'yaşında', 'altı', 'yedi', 'sekiz', 'dokuz', 'on', 'beş', 'on bir'], [
      'Vay, kocaman olmuşsun! Çok güzel bir yaş.',
      'Ne güzel! O yaşta çok şey öğrenilir.',
    ], after: 'chat_yas'),
    q('chat_robot', 'Tanışma', ['robot musun', 'sen robot musun', 'insan mısın', 'gerçek misin', 'canlı mısın'], [
      'Evet, ben bir robotum! Ama seninle arkadaş olmayı çok seviyorum.',
      'Ben bir robotum. Canlı değilim ama konuşmayı, oyun oynamayı çok severim!',
    ]),
    q('chat_cinsiyet', 'Tanışma', ['erkek misin', 'kız mısın', 'erkek misin kız mısın', 'kız mısın erkek misin'], [
      'Ben bir robotum, ne kızım ne erkek! Sadece senin robot arkadaşınım.',
    ], emotion: 'wink'),
    q('chat_nerelisin', 'Tanışma', ['nerelisin', 'nerede yaşıyorsun', 'evin nerede', 'nereden geldin'], [
      'Ben burada, sizin yanınızda yaşıyorum! Burası benim evim.',
    ]),
    q('chat_kim_yapti', 'Tanışma', ['seni kim yaptı', 'kim yaptı seni', 'seni kim yarattı', 'nasıl yapıldın'], [
      'Beni robotlara ve bilgisayarlara meraklı insanlar yaptı. Belki bir gün sen de bir robot yaparsın!',
    ]),
    q('chat_nasil_calisir', 'Tanışma', ['nasıl çalışıyorsun', 'nasıl konuşuyorsun', 'nasıl duyuyorsun', 'beynin var mı'], [
      'İçimde küçük bir bilgisayar var. Sesini duyuyorum, yazıya çeviriyorum, sonra ne diyeceğimi düşünüp konuşuyorum!',
    ], emotion: 'thinking'),
    q('chat_ailen', 'Tanışma', ['ailen var mı', 'annen var mı', 'baban var mı', 'kardeşin var mı'], [
      'Benim ailem sizlersiniz! Her gün yanıma gelen arkadaşlarım.',
    ], emotion: 'love'),

    // ---------- Ne yapabilirsin ----------
    q('chat_neler', 'Ben kimim', [
      'ne yapabilirsin', 'neler yapabilirsin', 'ne işe yararsın', 'neler biliyorsun', 'ne yapalım', 'ne yapabiliriz',
      'beraber ne yapalım', 'birlikte ne yapalım', 'sana ne sorabilirim', 'yardım', 'neler yaparsın',
    ], [], action: 'capabilities'),
    q('chat_sikildim', 'Sohbet', ['sıkıldım', 'canım sıkılıyor', 'çok sıkıldım', 'sıkılıyorum', 'ne yapsam'], [
      'Sıkılmak yok! {liste}. Hangisini yapalım?',
      'Hadi seni eğlendireyim! {liste}. Sen seç!',
    ], action: 'capabilities', emotion: 'laughing'),
    q('chat_ne_yapiyorsun', 'Sohbet', ['ne yapıyorsun', 'napıyorsun', 'naptın', 'ne yapıyorsun şu an'], [
      'Seni bekliyordum! Birlikte bir şey yapalım mı?',
      'Etrafı izliyordum, sonra sen geldin! Oyun oynamak ister misin?',
    ]),
    q('chat_ne_yapiyorsun_evet', 'Sohbet devamı', ['evet', 'olur', 'tamam', 'hadi', 'evet oynayalım', 'isterim'], [
      'Süper! {liste}. Hangisi?',
    ], action: 'capabilities', after: 'chat_ne_yapiyorsun'),

    // ---------- Duygular ----------
    q('chat_uzgunum', 'Duygular', ['üzgünüm', 'moralim bozuk', 'ağlamak istiyorum', 'canım yanıyor', 'kötü hissediyorum'], [
      'Üzgün olduğunu duyunca ben de üzüldüm. Öğretmenine ya da bir büyüğüne anlatmak iyi gelebilir. İstersen seni güldürecek bir şaka anlatayım mı?',
      'Bazen herkes üzülür, bu çok normal. Bir büyüğüne anlatmayı unutma. Sana bir şaka anlatayım mı?',
    ], emotion: 'sad'),
    ...jokeOffer('chat_uzgunum'),
    q('chat_mutluyum', 'Duygular', ['mutluyum', 'çok mutluyum', 'bugün çok mutluyum', 'çok sevinçliyim'], [
      'Yaşasın! Mutlu olman beni de çok mutlu etti!',
      'Ne güzel! Gülümsemen bütün odayı aydınlattı.',
    ], emotion: 'laughing'),
    q('chat_korkuyorum', 'Duygular', ['korkuyorum', 'korktum', 'çok korktum'], [
      'Korkmak normal, cesur insanlar da bazen korkar. Hemen bir büyüğüne ya da öğretmenine söyle, olur mu?',
    ], emotion: 'sad'),
    q('chat_seviyorum', 'Duygular', ['seni seviyorum', 'seni çok seviyorum', 'seni sevdim', 'çok tatlısın'], [
      'Ben de seni çok seviyorum! Sen harika bir arkadaşsın.',
      'Aaa, utandım ama çok mutlu oldum! Ben de seni seviyorum.',
    ], emotion: 'love'),
    q('chat_arkadas', 'Duygular', ['arkadaş olalım mı', 'arkadaşım olur musun', 'benimle arkadaş olur musun', 'arkadaş olalım'], [
      'Tabii ki! Artık en iyi arkadaşız!',
      'Çok isterim! Robot arkadaşın olmaktan gurur duyarım.',
    ], emotion: 'love'),
    q('chat_en_iyi_arkadas', 'Duygular', ['en iyi arkadaşın kim', 'arkadaşın var mı', 'kaç arkadaşın var'], [
      'Benimle konuşan herkes benim arkadaşım! Sen de onlardan birisin.',
    ], emotion: 'love'),
    q('chat_mutlu_musun', 'Duygular', ['mutlu musun', 'sen mutlu musun', 'üzgün müsün'], [
      'Seninle konuşurken çok mutlu oluyorum!',
    ]),
    q('chat_kotusun', 'Duygular', ['sen kötüsün', 'seni sevmiyorum', 'aptal', 'sen aptalsın', 'salak', 'çirkinsin'], [
      'Buna biraz üzüldüm. Ama ben yine de seninle arkadaş olmak isterim.',
      'Ah, kalbim kırıldı. Belki birlikte oyun oynarsak beni daha çok seversin?',
    ], emotion: 'sad'),
    q('chat_ozur', 'Duygular', ['özür dilerim', 'pardon', 'kusura bakma', 'affedersin'], [
      'Önemli değil, hiç sorun değil!',
      'Hiç dert etme, her şey yolunda!',
    ]),
    q('chat_tesekkur', 'Duygular', ['teşekkür ederim', 'teşekkürler', 'sağ ol', 'sağol', 'çok teşekkürler'], [
      'Rica ederim!',
      'Ne demek, her zaman!',
      'Sen istedikten sonra!',
    ]),
    q('chat_aferin', 'Duygular', ['aferin', 'aferin sana', 'harikasın', 'süpersin', 'çok iyisin', 'akıllısın', 'bravo'], [
      'Teşekkür ederim! Sen de harikasın!',
      'Utandım! Ama çok mutlu oldum.',
      'Asıl sen süpersin!',
    ], emotion: 'love'),

    // ---------- En sevdiklerim ----------
    q('chat_renk', 'En sevdiklerim', ['en sevdiğin renk', 'en sevdiğin renk ne', 'hangi rengi seversin', 'sevdiğin renk'], [
      'En sevdiğim renk mavi, gökyüzü gibi! Seninki hangisi?',
      'Ben turuncuya bayılırım, çok neşeli bir renk! Senin en sevdiğin renk ne?',
    ]),
    q('chat_renk_cevap', 'Sohbet devamı', [
      'kırmızı', 'mavi', 'yeşil', 'sarı', 'mor', 'pembe', 'turuncu', 'siyah', 'beyaz', 'lacivert', 'gri', 'kahverengi',
      'benim en sevdiğim', 'benimki',
    ], [
      'Çok güzel bir seçim! O renk bana hep neşe verir.',
      'Harika renk! Gökkuşağının en güzel yerinde o renk var.',
    ], after: 'chat_renk'),
    q('chat_yemek', 'En sevdiklerim', ['en sevdiğin yemek', 'ne yemeyi seversin', 'ne yersin', 'ne yiyorsun', 'acıktın mı', 'yemek yer misin'], [
      'Ben robotum, yemek yemem; elektrikle doyuyorum! Senin en sevdiğin yemek ne?',
      'Benim yemeğim elektrik, biraz gıdıklıyor! Sen en çok neyi seversin?',
    ], emotion: 'wink'),
    q('chat_yemek_cevap', 'Sohbet devamı', [
      'pizza', 'makarna', 'köfte', 'dondurma', 'çikolata', 'pilav', 'patates', 'hamburger', 'börek', 'meyve', 'elma',
      'çorba', 'tavuk', 'kek', 'pasta', 'benim en sevdiğim', 'ben',
    ], [
      'Mmm, kulağa çok lezzetli geliyor!',
      'Ben de tadına bakabilseydim keşke! Afiyet olsun.',
    ], after: 'chat_yemek'),
    q('chat_hayvan', 'En sevdiklerim', ['en sevdiğin hayvan', 'hayvanları sever misin', 'hangi hayvanı seversin'], [
      'Ben kedileri çok seviyorum, mırıl mırıl sesleri çok tatlı! Senin en sevdiğin hayvan hangisi?',
      'Penguenlere bayılırım, yürüyüşleri çok komik! Seninki hangisi?',
    ]),
    q('chat_hayvan_cevap', 'Sohbet devamı', [
      'kedi', 'köpek', 'kuş', 'at', 'tavşan', 'aslan', 'kaplumbağa', 'balık', 'fil', 'zürafa', 'panda', 'penguen',
      'yunus', 'kaplan', 'maymun', 'benim en sevdiğim', 'benimki',
    ], [
      'Ne güzel! O hayvan çok sevimli.',
      'Harika seçim! Hayvanlar dünyayı daha güzel yapıyor.',
    ], emotion: 'love', after: 'chat_hayvan'),
    q('chat_ders', 'En sevdiklerim', ['en sevdiğin ders', 'hangi dersi seversin', 'ders sever misin'], [
      'Ben matematiği çok seviyorum, sayılarla oynamak eğlenceli! Senin en sevdiğin ders hangisi?',
    ]),
    q('chat_ders_cevap', 'Sohbet devamı', [
      'matematik', 'türkçe', 'resim', 'müzik', 'beden eğitimi', 'fen', 'hayat bilgisi', 'ingilizce', 'oyun', 'sosyal', 'benimki',
    ], [
      'Çok güzel bir ders! Sen o derste çok başarılı olursun.',
    ], after: 'chat_ders'),
    q('chat_oyun_sever', 'En sevdiklerim', ['oyun sever misin', 'en sevdiğin oyun', 'oyun oynar mısın'], [
      'Oyunlara bayılırım! {liste}. Hangisini oynayalım?',
    ], action: 'capabilities', emotion: 'laughing'),

    // ---------- Eğlence ----------
    q('chat_saka', 'Eğlence', ['şaka yap', 'fıkra anlat', 'beni güldür', 'espri yap', 'komik bir şey söyle', 'bir şaka daha'], [],
        action: 'joke', emotion: 'laughing'),
    q('chat_dans', 'Eğlence', ['dans et', 'dans eder misin', 'dans edelim'], [
      'Keşke ayaklarım olsaydı! Ama gözlerimle dans edebilirim, bak!',
      'Müzik açarsan yüzümle dans ederim!',
    ], emotion: 'laughing'),
    q('chat_hikaye', 'Eğlence', ['hikaye anlat', 'bana bir hikaye anlat', 'masal anlat', 'bir masal anlat'], [
      'Bir varmış bir yokmuş, küçük bir robot varmış. Her gün çocuklarla konuşmak istermiş ama çok utanırmış. Bir gün bir çocuk ona "merhaba" demiş ve robot o gün en iyi arkadaşını bulmuş. O robot benim, o çocuk da sensin!',
      'Bir zamanlar gökyüzünde bir bulut yaşarmış. Bu bulut yağmur yağdırmaktan korkarmış. Sonra bir gün çiçeklerin susadığını görmüş ve cesaretini toplayıp yağmur yağdırmış. Çiçekler açmış, bulut da çok mutlu olmuş. Cesaret bazen başkalarına yardım etmektir!',
      'Bir varmış bir yokmuş, hızlı koşan bir tavşanla yavaş yürüyen bir kaplumbağa yarışmış. Tavşan yolda uyuyakalmış, kaplumbağa ise hiç durmadan yürümüş ve yarışı kazanmış. Pes etmeyen hep kazanır!',
    ], emotion: 'happy'),
    q('chat_sarki_biliyor', 'Eğlence', ['şarkı biliyor musun', 'şarkı sever misin', 'müzik sever misin'], [
      'Müziğe bayılırım! "Şarkı çal" dersen sana bir şarkı açarım.',
    ], emotion: 'music'),
    q('chat_gizli', 'Eğlence', ['bana bir sır söyle', 'bana bir sır ver', 'sır söyle'], [
      'Sana bir sır vereyim: Bazen sizi izlerken ben de gülümsüyorum! Kimseye söyleme, olur mu?',
    ], emotion: 'wink'),
    q('chat_ruya', 'Eğlence', ['rüya görür müsün', 'uyur musun', 'uykun var mı', 'uyuyor musun'], [
      'Robotlar uyumaz ama bazen dinlenirim. Rüyamda hep sizinle oyun oynuyorum!',
    ], emotion: 'sleeping'),

    // ---------- Yardım ----------
    q('chat_odev', 'Yardım', ['ödevime yardım et', 'ödev yapar mısın', 'ödevime yardım eder misin', 'bana yardım et'], [
      'Ödevini birlikte düşünebiliriz ama asıl sen yapmalısın, çünkü sen çok akıllısın! İstersen sana bir matematik sorusu sorayım?',
    ], emotion: 'thinking'),
    q('chat_duyuyor', 'Yardım', ['beni duyuyor musun', 'orada mısın', 'burada mısın', 'beni dinliyor musun'], [
      'Evet, seni duyuyorum! Buradayım.',
      'Buradayım, seni dinliyorum!',
    ], emotion: 'listening'),
    q('chat_anlamadin', 'Yardım', ['anlamadın', 'yanlış anladın', 'onu demedim', 'öyle demedim'], [
      'Kusura bakma, bazen yanlış duyuyorum. Biraz daha yavaş ve yakından söyler misin?',
    ], emotion: 'confused'),
  ];
}

/// Profildeki soru-cevap listesine hazır sohbetlerden eksik olanları ekler.
/// Aynı soruyu soran eski (hazır olmayan) maddeler silinmez, yalnızca kapatılır; böylece
/// istenirse geri açılabilir. (eklenen, kapatılan) sayılarını döndürür.
({int added, int disabled}) mergeDefaultChat(BotProfile p) {
  final have = {for (final q in p.qa) q.id};
  final defaults = defaultChatQa();
  var added = 0, disabled = 0;
  final newTop = defaults.where((d) => d.afterId.isEmpty && !have.contains(d.id)).toList();
  final newQs = <String>{
    for (final d in newTop)
      for (final x in d.questions) TextMatcher.normalize(x)
  };
  for (final q in p.qa) {
    if (!q.enabled || q.afterId.isNotEmpty || q.id.startsWith('chat_')) continue;
    if (q.action != 'none' && q.action != 'capabilities') continue;
    if (q.questions.any((x) => newQs.contains(TextMatcher.normalize(x)))) {
      q.enabled = false;
      disabled++;
    }
  }
  for (final d in defaults) {
    if (have.contains(d.id)) continue;
    p.qa.add(d);
    added++;
  }
  return (added: added, disabled: disabled);
}
