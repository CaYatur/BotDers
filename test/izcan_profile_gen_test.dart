// İZCAN profil dosyasını genişletir. Yalnızca elle çalıştırılır:
//   GEN_IZCAN=1 flutter test test/izcan_profile_gen_test.dart
// profiles/izcan_profil.json dosyasını yerinde günceller. Kendi maddeleri (izcan_*) korunur,
// yalnızca yeni söyleyişler ve sıcak cevap seçenekleri eklenir; hazır sohbetlerden
// İZCAN'ın kendi sorularıyla çakışmayanlar eklenir.
import 'dart:convert';
import 'dart:io';

import 'package:bot_ders/models/bot_profile.dart';
import 'package:bot_ders/models/default_chat.dart';
import 'package:bot_ders/services/text_matcher.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('İZCAN profilini genişlet', () {
    final file = File('profiles/izcan_profil.json');
    final p = BotProfile.fromJson(jsonDecode(file.readAsStringSync()) as Map<String, dynamic>);
    QaItem byId(String id) => p.qa.firstWhere((q) => q.id == id);
    void addAnswers(String id, List<String> more) {
      final q = byId(id);
      for (final a in more) {
        if (!q.answers.contains(a)) q.answers.add(a);
      }
    }

    void addQuestions(String id, List<String> more) {
      final q = byId(id);
      final have = {for (final x in q.questions) TextMatcher.normalize(x)};
      for (final x in more) {
        if (have.add(TextMatcher.normalize(x))) q.questions.add(x);
      }
    }

    final chat = {for (final q in defaultChatQa()) q.id: q};

    // Hazır sohbetin İZCAN'daki karşılığı: cevap seçenekleri ve devam maddeleri oraya bağlanır.
    const mapTo = {
      'chat_merhaba': 'izcan_18',
      'chat_gulegule': 'izcan_23',
      'chat_nasilsin': 'izcan_24',
      'chat_tesekkur': 'izcan_26',
      'chat_adin_ne': 'izcan_02',
      'chat_yas': 'izcan_03',
      'chat_saka': 'izcan_29',
    };
    addAnswers('izcan_18', chat['chat_merhaba']!.answers);
    addAnswers('izcan_19', ['Günaydın! Bugün çok güzel bir gün olacak, hissediyorum!', 'Günaydın güneş ışığım!']);
    addAnswers('izcan_20', ['İyi günler! Seni görmek ne güzel.']);
    addAnswers('izcan_21', ['İyi akşamlar! Bugün nasıl geçti?']);
    addAnswers('izcan_22', ['Hoş geldin! Seni bekliyordum.', 'Hoş geldin! Bugün neler yapalım?']);
    addAnswers('izcan_23', chat['chat_gulegule']!.answers);
    addAnswers('izcan_24', chat['chat_nasilsin']!.answers);
    addAnswers('izcan_26', chat['chat_tesekkur']!.answers);
    addAnswers('izcan_02', ['Benim adım İzcan, İz Akademi\'nin canıyım! Peki senin adın ne?']);
    addAnswers('izcan_03', ['Ben bir robotum, yaşım yok ama kalbim hep çocuk! Sen kaç yaşındasın?']);
    addAnswers('izcan_14', ['Tabii ki! Artık arkadaşız!', 'Çok isterim! Robot arkadaşın olmaktan gurur duyarım.']);
    addAnswers('izcan_15', ['Ben de seni çok seviyorum! Sen harika bir arkadaşsın.']);
    addAnswers('izcan_16', ['Tabii! Komik bir şey duyunca gözlerim gülüyor. Bir şaka anlatayım mı?']);
    addAnswers('izcan_25', ['Süper! İyi olmana çok sevindim.', 'Ne güzel! O zaman birlikte eğlenelim mi?']);
    addQuestions('izcan_18', ['Selamlar', 'Hey İzcan', 'Merhabalar', 'Selam İzcan']);
    addQuestions('izcan_24', ['Nasıl gidiyor', 'İyi misin', 'Keyfin nasıl', 'İzcan nasılsın']);
    addQuestions('izcan_29', chat['chat_saka']!.questions);
    addQuestions('izcan_26', ['Çok teşekkürler']);

    final izcanQs = <String>{
      for (final q in p.qa)
        for (final x in q.questions) TextMatcher.normalize(x)
    };
    // Hazır sohbet id'si → profildeki id (eşlenen ya da eklenen).
    final remap = <String, String>{...mapTo};
    var addedCount = 0;
    for (final c in defaultChatQa()) {
      // Şarkı soruları İZCAN'ın kendi şarkı maddesinde.
      if (mapTo.containsKey(c.id) || c.id == 'chat_saka' || c.id == 'chat_sarki_biliyor') continue;
      if (p.qa.any((q) => q.id == c.id)) continue;
      if (c.afterId.isNotEmpty) {
        final after = remap[c.afterId];
        if (after == null) continue; // üstü eklenmediyse devamı da eklenmez
        final id = after == c.afterId ? c.id : 'izcan_c_${c.id.replaceFirst('chat_', '')}';
        p.qa.add(QaItem.fromJson(c.toJson())
          ..id = id
          ..afterId = after);
        remap[c.id] = id;
        addedCount++;
        continue;
      }
      // İZCAN'ın kendi sorularıyla aynı olan söyleyişler çıkarılır; İZCAN'ın cevabı geçerli kalsın.
      final qs = c.questions.where((x) => !izcanQs.contains(TextMatcher.normalize(x))).toList();
      if (qs.isEmpty) continue;
      if (qs.length < c.questions.length && c.questions.length - qs.length >= qs.length) {
        continue; // çoğu çakışıyorsa İZCAN'ın maddesi zaten bunu karşılıyor
      }
      p.qa.add(QaItem.fromJson(c.toJson())..questions = qs);
      remap[c.id] = c.id;
      addedCount++;
    }

    final cv = p.conversation;
    cv.fallbacks = [
      'Bunu bilmiyorum ama bana "neler yapabilirsin" diye sorabilirsin!',
      "Hmm, bunu bilmiyorum. Bana 'sen kimsin' diye sorabilirsin!",
      'Onu henüz öğrenmedim ama seninle oyun oynayabilirim!',
    ];
    cv.wakeAliases = [
      'İzcan\'ı', 'İzcanım', 'Biz can', 'Bu can', 'Siz can', 'Tezcan', 'Nezcan', 'Dizcan', 'Lizcan', 'İzca', 'İzce',
      'İzle', 'İzjan', 'İzcat', 'İzcap', 'Can',
    ];
    cv.capabilityIntros = [
      'Benimle neler yapabilirsin biliyor musun? {liste}. Hangisini istersin?',
      'İzcan olarak çok şey bilirim! {liste}. Hadi birini seç!',
    ];
    p.games.wrongReplies = ['Olmadı.', 'Bu sefer olmadı.', 'Hımm, o değil.'];
    p.features['wakeHint'] = true;
    p.features['listenWhileSpeaking'] = false;
    p.features.remove('earlyListen');

    const enc = JsonEncoder.withIndent('  ');
    file.writeAsStringSync('${enc.convert(p.toJson())}\n');
    // ignore: avoid_print
    print('İZCAN: ${p.qa.length} soru-cevap, $addedCount hazır sohbet eklendi');
  }, skip: Platform.environment['GEN_IZCAN'] == '1' ? false : 'GEN_IZCAN=1 ile çalıştırılır');
}
