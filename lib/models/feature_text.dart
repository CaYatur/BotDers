import '../services/text_matcher.dart';

/// Kapalı bir özellikten bahseden cümleleri ayıklar.
///
/// Örneğin "Ders programı soruları" kapalıyken robot karşılamada, "anlamadım"
/// cevabında, yardımda ya da boşta konuşurken "ders programını öğrenmek istersen
/// adını söyle" dememeli. Metin cümlelere (ve gerekirse virgülle ayrılmış
/// parçalara) bölünür; kapalı özellikten bahseden parçalar atılır.
class FeatureText {
  /// Özellik anahtarı → o özellikten bahsettiğini gösteren sözcükler (sadeleştirilmiş halde).
  static const Map<String, List<String>> mentions = {
    'scheduleQueries': [
      'ders program',
      'derslerin',
      'derslerini',
      'dersin ne',
      'dersim',
      'teneffus ne zaman',
      'adini soyle',
      'adini soylersen',
      'adini soyler',
    ],
    'music': ['sarki', 'muzik'],
    'quiz': ['yarisma', 'bilmece'],
    'guessGame': ['sayi tahmin', 'sayi tuttum'],
    'facts': ['gunun bilgisi'],
    'timer': ['sayac'],
  };

  /// Metnin kapalı bir özellikten bahsedip bahsetmediği.
  static bool mentionsDisabled(String text, bool Function(String key) feature) {
    final n = ' ${TextMatcher.normalize(text)} ';
    for (final e in mentions.entries) {
      if (feature(e.key)) continue;
      for (final w in e.value) {
        if (n.contains(' $w')) return true;
      }
    }
    return false;
  }

  /// Kapalı özelliklerden bahseden kısımları çıkarılmış metin; hiçbir şey kalmazsa null.
  static String? clean(String text, bool Function(String key) feature) {
    if (!mentionsDisabled(text, feature)) return text;
    final sentences = RegExp(r'[^.!?]+[.!?]*').allMatches(text).map((m) => m.group(0)!.trim()).where((s) => s.isNotEmpty);
    final kept = <String>[];
    for (final s in sentences) {
      if (!mentionsDisabled(s, feature)) {
        kept.add(s);
        continue;
      }
      // Cümlenin içinde virgülle ayrılmış parçalardan yalnızca sorunlu olanı at.
      final end = RegExp(r'[.!?]+$').firstMatch(s)?.group(0) ?? '';
      final body = s.substring(0, s.length - end.length);
      final parts = body.split(RegExp(r',\s*|\s+ve\s+|\s+ya da\s+'));
      if (parts.length < 2) continue;
      final ok = parts.where((p) => p.trim().isNotEmpty && !mentionsDisabled(p, feature)).map((p) => p.trim()).toList();
      if (ok.isEmpty) continue;
      var joined = ok.length == 1 ? ok.first : '${ok.sublist(0, ok.length - 1).join(', ')} ve ${ok.last}';
      // "da/de" bağlacıyla başlayan ikinci parça baştaysa da anlamlı kalsın.
      joined = _capitalize(joined);
      kept.add('$joined${end.isEmpty ? '.' : end}');
    }
    if (kept.isEmpty) return null;
    return kept.join(' ');
  }

  static String _capitalize(String s) {
    if (s.isEmpty) return s;
    final first = s[0];
    final up = first == 'i' ? 'İ' : (first == 'ı' ? 'I' : first.toUpperCase());
    return '$up${s.substring(1)}';
  }
}
