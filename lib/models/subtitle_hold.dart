import 'dart:math' as math;

/// Altyazıyı okunabilecek kadar ekranda tutar.
///
/// Robotun konuşması bitince (ya da yüz ifadesi değişip dinlemeye geçince) altyazı
/// hemen kaybolmaz: [lingerSeconds] kadar daha ve istenirse cümlenin uzunluğuna
/// göre hesaplanan okuma süresi dolana kadar ekranda kalır. Yeni bir cümle gelince
/// eskisi beklemeden değişir. Şarkı adı gibi konuşma olmayan yazılar beklemez.
class SubtitleHold {
  String _text = '';
  bool _lingers = false;
  DateTime _since = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime? _endedAt;
  DateTime? _deadline;

  /// Bir cümleyi rahat okumak için gereken süre (çocuklar için yavaş okuma hızı).
  static Duration readDuration(String text) =>
      Duration(milliseconds: math.min(20000, 1200 + text.length * 75));

  /// O an ekranda olması gereken yazıyı döndürür.
  String update(
    String live, {
    required bool isSpeech,
    required DateTime now,
    required double lingerSeconds,
    required bool readTime,
  }) {
    if (live.isNotEmpty) {
      if (live != _text) {
        _text = live;
        _since = now;
      }
      _lingers = isSpeech;
      _endedAt = null;
      _deadline = null;
      return live;
    }
    if (_text.isEmpty) return '';
    if (!_lingers) return _clear();
    _endedAt ??= now;
    var deadline = _endedAt!.add(Duration(milliseconds: (lingerSeconds * 1000).round()));
    if (readTime) {
      final read = _since.add(readDuration(_text));
      if (read.isAfter(deadline)) deadline = read;
    }
    if (!now.isBefore(deadline)) return _clear();
    _deadline = deadline;
    return _text;
  }

  /// Bekleyen yazının ne kadar sonra kalkacağı; bekleyen yoksa null.
  Duration? remaining(DateTime now) {
    final d = _deadline;
    if (d == null || _text.isEmpty) return null;
    final r = d.difference(now);
    return r.isNegative ? Duration.zero : r;
  }

  String _clear() {
    _text = '';
    _lingers = false;
    _endedAt = null;
    _deadline = null;
    return '';
  }
}
