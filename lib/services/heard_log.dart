import 'package:flutter/foundation.dart';

/// Robotun son duyduklarının ve her birine ne yaptığının kısa kaydı.
/// "Neden cevap vermedi?" sorusunun cevabı burada: ad duyulmadı, ses anlaşılamadı,
/// cümle çok kısaydı, cevap verildi… Yönetimde "Son duyulanlar" olarak görünür.
class HeardEntry {
  final DateTime at;
  final String text;
  final String outcome;

  /// Ad söylenmediği için cevap verilmedi (yönetimden "Bunu ad olarak say" denebilir).
  final bool nameMissing;

  const HeardEntry(this.at, this.text, this.outcome, {this.nameMissing = false});
}

class HeardLog extends ChangeNotifier {
  HeardLog._();
  static final HeardLog instance = HeardLog._();

  static const int maxEntries = 40;
  final List<HeardEntry> _entries = [];

  /// En yeni başta.
  List<HeardEntry> get entries => List.unmodifiable(_entries.reversed);

  void add(String text, String outcome, {bool nameMissing = false}) {
    _entries.add(HeardEntry(DateTime.now(), text, outcome, nameMissing: nameMissing));
    if (_entries.length > maxEntries) _entries.removeRange(0, _entries.length - maxEntries);
    debugPrint('Duyulan: "$text" → $outcome');
    notifyListeners();
  }

  void clear() {
    _entries.clear();
    notifyListeners();
  }
}
