import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'profile_service.dart';
import 'storage_service.dart';
import 'text_matcher.dart';

/// Anlaşılmayan bir cümle (yönetimden soru-cevaba eklenebilir).
class UnknownPhrase {
  final String text;
  int count;
  DateTime last;
  UnknownPhrase(this.text, this.count, this.last);

  Map<String, dynamic> toJson() => {'text': text, 'count': count, 'last': last.toIso8601String()};
  factory UnknownPhrase.fromJson(Map j) => UnknownPhrase(
      j['text']?.toString() ?? '', (j['count'] as num?)?.toInt() ?? 1, DateTime.tryParse('${j['last']}') ?? DateTime.now());
}

/// Robotun kullanım istatistikleri ve anlaşılmayan cümle kaydı.
/// Profil dosyasına girmez; her tablet kendi kaydını tutar.
class StatsService extends ChangeNotifier {
  final StorageService _storage;
  final ProfileService _profiles;
  StatsService(this._storage, this._profiles);

  static const _maxUnknown = 200;
  static const _keepDays = 60;

  Box? _box;
  final List<UnknownPhrase> _unknown = [];
  final Map<String, Map<String, int>> _daily = {}; // yyyy-mm-dd -> sayaçlar
  final Map<String, int> _qaHits = {}; // soru-cevap id -> kaç kez
  Timer? _saveTimer;

  List<UnknownPhrase> get unknown => List.unmodifiable(_unknown);

  Future<void> init() async {
    try {
      _box = await _storage.openRawBox('botStats');
      final raw = _box!.get('json');
      if (raw is String && raw.isNotEmpty) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        for (final u in (j['unknown'] as List? ?? const [])) {
          if (u is Map) _unknown.add(UnknownPhrase.fromJson(u));
        }
        (j['daily'] as Map? ?? const {}).forEach((k, v) {
          if (v is Map) _daily[k.toString()] = v.map((a, b) => MapEntry(a.toString(), (b as num).toInt()));
        });
        (j['qaHits'] as Map? ?? const {}).forEach((k, v) {
          if (v is num) _qaHits[k.toString()] = v.toInt();
        });
      }
    } catch (e) {
      debugPrint('İstatistik okunamadı: $e');
    }
  }

  static String dayKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  void _count(String kind, [int by = 1]) {
    final m = _daily.putIfAbsent(dayKey(DateTime.now()), () => {});
    m[kind] = (m[kind] ?? 0) + by;
  }

  /// Olay sayacı: heard, answered, unknown, song, quiz, quizCorrect, quizAsked, announcement, touch, timer
  void event(String kind) {
    _count(kind);
    _changed();
  }

  void logAnswered(String qaId) {
    _qaHits[qaId] = (_qaHits[qaId] ?? 0) + 1;
    _count('answered');
    _changed();
  }

  void logUnknown(String text) {
    _count('unknown');
    final p = _profiles.profile;
    final clean = text.trim();
    final norm = TextMatcher.normalize(clean);
    if (!p.feature('questionLog') || norm.length < 4) {
      _changed();
      return;
    }
    if (p.conversation.unknownLogIgnore.any((w) => TextMatcher.normalize(w) == norm)) {
      _changed();
      return;
    }
    final existing = _unknown.where((u) => TextMatcher.normalize(u.text) == norm);
    if (existing.isNotEmpty) {
      existing.first
        ..count += 1
        ..last = DateTime.now();
    } else {
      _unknown.add(UnknownPhrase(clean, 1, DateTime.now()));
      if (_unknown.length > _maxUnknown) {
        _unknown.sort((a, b) => a.last.compareTo(b.last));
        _unknown.removeAt(0);
      }
    }
    _changed();
  }

  void dismissUnknown(String text) {
    _unknown.removeWhere((u) => u.text == text);
    _changed();
  }

  void clearUnknown() {
    _unknown.clear();
    _changed();
  }

  void clearAll() {
    _unknown.clear();
    _daily.clear();
    _qaHits.clear();
    _changed();
  }

  /// En çok sorulandan aza sıralı anlaşılmayan cümleler.
  List<UnknownPhrase> unknownSorted() {
    final l = [..._unknown];
    l.sort((a, b) => b.count != a.count ? b.count.compareTo(a.count) : b.last.compareTo(a.last));
    return l;
  }

  Map<String, int> day(DateTime d) => Map.unmodifiable(_daily[dayKey(d)] ?? const {});

  /// Son [days] günün toplamı.
  Map<String, int> lastDays(int days) {
    final out = <String, int>{};
    final now = DateTime.now();
    for (var i = 0; i < days; i++) {
      (_daily[dayKey(now.subtract(Duration(days: i)))] ?? const {}).forEach((k, v) => out[k] = (out[k] ?? 0) + v);
    }
    return out;
  }

  /// En çok sorulan soru-cevap kalemleri (id, sayı).
  List<MapEntry<String, int>> topQa([int n = 10]) {
    final l = _qaHits.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return l.take(n).toList();
  }

  Map<String, dynamic> toJson() => {
        'unknown': _unknown.map((u) => u.toJson()).toList(),
        'daily': _daily,
        'qaHits': _qaHits,
      };

  void _changed() {
    notifyListeners();
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 3), _save);
  }

  void _save() {
    final cutoff = dayKey(DateTime.now().subtract(const Duration(days: _keepDays)));
    _daily.removeWhere((k, _) => k.compareTo(cutoff) < 0);
    try {
      _box?.put('json', jsonEncode(toJson()));
    } catch (e) {
      debugPrint('İstatistik kaydedilemedi: $e');
    }
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _save();
    super.dispose();
  }
}
