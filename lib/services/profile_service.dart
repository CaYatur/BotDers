import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import '../models/bot_profile.dart';
import '../models/feature_text.dart';
import '../models/default_profile.dart';
import '../models/schedule_entry.dart';
import 'storage_service.dart';

class ImportResult {
  final bool ok;
  final String message;
  final List<String> missingSongs;
  ImportResult(this.ok, this.message, [this.missingSongs = const []]);
}

/// Botun düzenlenebilir profilini (ad, yüz, özellikler, duyurular, şarkılar, soru-cevaplar)
/// saklar, değişiklikleri yayar ve tek dosya olarak içe/dışa aktarır.
class ProfileService extends ChangeNotifier {
  final StorageService _storage;
  ProfileService(this._storage);

  static const _boxName = 'botProfile';
  late Box _box;
  late BotProfile _profile;
  final _random = Random();

  BotProfile get profile => _profile;
  String get botName => _profile.botName;
  bool feature(String key) => _profile.feature(key);
  bool featureSetting(String key) => _profile.featureSetting(key);

  String get songsDir => '${_storage.dataPath}${Platform.pathSeparator}songs';
  String get imagesDir => '${_storage.dataPath}${Platform.pathSeparator}images';

  /// Arka plan resminin tam yolu; dosya yoksa null.
  String? imagePath(String file) {
    if (file.isEmpty || file.contains('/') || file.contains('\\') || file.startsWith('.')) return null;
    final p = '$imagesDir${Platform.pathSeparator}$file';
    return File(p).existsSync() ? p : null;
  }

  /// Arka plan resmini kaydeder ve yüz ayarına bağlar.
  Future<void> setBackgroundImage(Uint8List bytes, String originalName) async {
    await Directory(imagesDir).create(recursive: true);
    final ext = originalName.contains('.') ? originalName.split('.').last.toLowerCase() : 'png';
    final safeExt = RegExp(r'^[a-z0-9]{2,5}$').hasMatch(ext) ? ext : 'png';
    final name = 'arkaplan_${DateTime.now().millisecondsSinceEpoch}.$safeExt';
    await File('$imagesDir${Platform.pathSeparator}$name').writeAsBytes(bytes, flush: true);
    final old = _profile.face.bgImage;
    _profile.face.bgImage = name;
    _profile.face.bgStyle = 'image';
    await save();
    notifyListeners();
    if (old.isNotEmpty && old != name) {
      try {
        await File('$imagesDir${Platform.pathSeparator}$old').delete();
      } catch (_) {}
    }
  }

  Future<void> init() async {
    _box = await _storage.openRawBox(_boxName);
    final raw = _box.get('json');
    BotProfile? loaded;
    if (raw is String && raw.isNotEmpty) {
      try {
        loaded = BotProfile.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } catch (e) {
        debugPrint('Profil okunamadı, varsayılan kullanılacak: $e');
      }
    }
    // İlk açılış: eski sürümdeki bot adını koru.
    _profile = loaded ?? buildDefaultProfile(botName: _storage.botName);
    await Directory(songsDir).create(recursive: true);
    await Directory(imagesDir).create(recursive: true);
    if (loaded == null) await save();
  }

  Future<void> save() async {
    await _box.put('json', jsonEncode(_profile.toJson()));
    if (_storage.botName != _profile.botName) {
      await _storage.setBotName(_profile.botName);
    }
    notifyListeners();
  }

  /// Profili değiştirip kaydeder: `profile.update((p) => p.botName = 'İZCAN')`.
  Future<void> update(void Function(BotProfile p) change) async {
    change(_profile);
    await save();
  }

  Timer? _saveTimer;

  /// Yerinde yapılan bir değişikliği hemen gösterir, kaydı kısa bir süre sonra yapar
  /// (yazı yazarken her harfte diske yazmamak için).
  void touch() {
    notifyListeners();
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 700), save);
  }

  Future<void> replace(BotProfile p) async {
    _profile = p;
    await save();
  }

  Future<void> resetToDefault() async {
    _profile = buildDefaultProfile();
    await save();
  }

  // ---------- Metin yardımcıları ----------

  /// Listeden rastgele bir cümle seçer. Kapalı bir özellikten bahseden cümleler
  /// (ör. ders programı soruları kapalıyken "adını söyle, ders programını söyleyeyim")
  /// ayıklanır ya da o kısmı çıkarılarak kullanılır.
  /// Listeden rastgele bir cümle seçer; aynı listeden son seçilenleri tekrar etmez
  /// (çocuk aynı soruyu sorunca hep aynı cevabı duymasın).
  String pick(List<String> options, {String fallback = '', String? key}) {
    final usable = options.map((o) => FeatureText.clean(o, feature)).whereType<String>().toList();
    if (usable.isEmpty) return fallback;
    if (usable.length == 1) return usable.first;
    final k = key ?? usable.join('\u0001').hashCode.toString();
    final recent = _recentPicks.putIfAbsent(k, () => <String>[]);
    final avoid = recent.length > usable.length - 1 ? recent.sublist(recent.length - (usable.length - 1)) : recent;
    var pool = usable.where((u) => !avoid.contains(u)).toList();
    if (pool.isEmpty) pool = usable;
    final choice = pool[_random.nextInt(pool.length)];
    recent.add(choice);
    if (recent.length > 3) recent.removeAt(0);
    if (_recentPicks.length > 300) _recentPicks.remove(_recentPicks.keys.first);
    return choice;
  }

  final Map<String, List<String>> _recentPicks = {};

  static const _dayNames = ['Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar'];
  static const _monthNames = [
    'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran',
    'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık'
  ];

  static String timeGreeting([DateTime? at]) {
    final h = (at ?? DateTime.now()).hour;
    if (h >= 5 && h < 12) return 'Günaydın';
    if (h >= 12 && h < 18) return 'İyi günler';
    return 'İyi akşamlar';
  }

  /// {ad}, {saat}, {gün}, {tarih}, {selam} yer tutucularını doldurur.
  String fill(String text, [DateTime? at]) {
    final now = at ?? DateTime.now();
    final saat = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    return text
        .replaceAll('{ad}', _profile.botName)
        .replaceAll('{saat}', saat)
        .replaceAll('{gün}', _dayNames[now.weekday - 1])
        .replaceAll('{gun}', _dayNames[now.weekday - 1])
        .replaceAll('{tarih}', '${now.day} ${_monthNames[now.month - 1]}')
        .replaceAll('{selam}', timeGreeting(now));
  }

  // ---------- Şarkılar ----------

  String? songPath(Song s) {
    if (s.file.isEmpty) return null;
    final f = File('$songsDir${Platform.pathSeparator}${s.file}');
    return f.existsSync() ? f.path : null;
  }

  bool songAvailable(Song s) => songPath(s) != null;

  String _safeFileName(String id, String originalName) {
    final dot = originalName.lastIndexOf('.');
    var ext = dot >= 0 ? originalName.substring(dot).toLowerCase() : '.mp3';
    if (!RegExp(r'^\.[a-z0-9]{1,5}$').hasMatch(ext)) ext = '.mp3';
    return '$id$ext';
  }

  /// Bir ses dosyasını şarkı olarak ekler (veya [existing] şarkının dosyasını değiştirir).
  Future<Song> addSongBytes(Uint8List bytes, String originalName, {String? name, Song? existing}) async {
    final song = existing ?? Song(name: name ?? _stripExt(originalName));
    final fileName = _safeFileName(song.id, originalName);
    if (existing != null && existing.file.isNotEmpty && existing.file != fileName) {
      final old = File('$songsDir${Platform.pathSeparator}${existing.file}');
      if (old.existsSync()) await old.delete();
    }
    await File('$songsDir${Platform.pathSeparator}$fileName').writeAsBytes(bytes, flush: true);
    song.file = fileName;
    if (existing == null) _profile.songs.add(song);
    await save();
    return song;
  }

  Future<void> deleteSong(Song s) async {
    final path = songPath(s);
    if (path != null) {
      try {
        await File(path).delete();
      } catch (_) {}
    }
    _profile.songs.removeWhere((x) => x.id == s.id);
    await save();
  }

  static String _stripExt(String n) {
    final base = n.split(RegExp(r'[\\/]')).last;
    final dot = base.lastIndexOf('.');
    return dot > 0 ? base.substring(0, dot) : base;
  }

  // ---------- Dışa aktarma ----------

  Map<String, dynamic> _exportMap({bool includeSchool = false, bool includeDisplay = true}) {
    final m = _profile.toJson();
    m['exportedAt'] = DateTime.now().toIso8601String();
    if (includeDisplay) m['displayPrefs'] = _storage.exportDisplayPrefs();
    if (includeSchool) m['school'] = _storage.exportSchoolData();
    return m;
  }

  String exportJson({bool includeSchool = false}) =>
      const JsonEncoder.withIndent('  ').convert(_exportMap(includeSchool: includeSchool));

  /// Şarkı dosyalarıyla birlikte tek bir .zip olarak dışa aktarır.
  Uint8List exportZip({bool includeSchool = false}) {
    final archive = Archive();
    final json = utf8.encode(exportJson(includeSchool: includeSchool));
    archive.addFile(ArchiveFile.bytes('profile.json', json));
    for (final s in _profile.songs) {
      final p = songPath(s);
      if (p != null) {
        archive.addFile(ArchiveFile.bytes('songs/${s.file}', File(p).readAsBytesSync()));
      }
    }
    final img = imagePath(_profile.face.bgImage);
    if (img != null) {
      archive.addFile(ArchiveFile.bytes('images/${_profile.face.bgImage}', File(img).readAsBytesSync()));
    }
    return ZipEncoder().encodeBytes(archive);
  }

  String get exportBaseName {
    final n = _profile.botName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9çğıöşü]+'), '_');
    return '${n.isEmpty ? 'bot' : n}_profil';
  }

  // ---------- İçe aktarma ----------

  /// .json veya .zip profil dosyasını içe aktarır.
  /// [keepSchool] true ise dosyada okul verisi olsa bile mevcut okul verisine dokunulmaz.
  Future<ImportResult> importBytes(Uint8List bytes, String fileName, {bool keepSchool = false}) async {
    try {
      Map<String, dynamic>? data;
      final songFiles = <String, Uint8List>{};
      final imageFiles = <String, Uint8List>{};
      final isZip = bytes.length > 4 && bytes[0] == 0x50 && bytes[1] == 0x4B;
      if (isZip) {
        final archive = ZipDecoder().decodeBytes(bytes);
        for (final f in archive.files) {
          if (!f.isFile) continue;
          final name = f.name.replaceAll('\\', '/');
          if (name.endsWith('.json') && data == null && !name.contains('/')) {
            data = jsonDecode(utf8.decode(f.content)) as Map<String, dynamic>;
          } else if (name.startsWith('songs/')) {
            songFiles[name.substring(6)] = f.content;
          } else if (name.startsWith('images/')) {
            imageFiles[name.substring(7)] = f.content;
          }
        }
        if (data == null) return ImportResult(false, 'Zip içinde profil (.json) dosyası bulunamadı.');
      } else {
        var text = utf8.decode(bytes, allowMalformed: true);
        if (text.startsWith('﻿')) text = text.substring(1);
        data = jsonDecode(text) as Map<String, dynamic>;
      }
      return await importMap(data, songFiles: songFiles, imageFiles: imageFiles, keepSchool: keepSchool);
    } catch (e) {
      return ImportResult(false, 'Dosya okunamadı: $e');
    }
  }

  Future<ImportResult> importMap(Map<String, dynamic> data,
      {Map<String, Uint8List> songFiles = const {},
      Map<String, Uint8List> imageFiles = const {},
      bool keepSchool = false}) async {
    if (data['format'] != null && data['format'] != BotProfile.formatName) {
      return ImportResult(false, 'Bu dosya bir bot profili değil.');
    }
    final incoming = BotProfile.fromJson(data);

    // Şarkı dosyalarını yaz; profilde olup dosyası gelmeyenleri, elimizde varsa koru.
    final missing = <String>[];
    for (final s in incoming.songs) {
      final bytes = s.file.isNotEmpty ? songFiles[s.file] : null;
      if (bytes != null) {
        final fileName = _safeFileName(s.id, s.file);
        await File('$songsDir${Platform.pathSeparator}$fileName').writeAsBytes(bytes, flush: true);
        s.file = fileName;
      } else {
        final existing = _profile.songById(s.id);
        if (existing != null && songAvailable(existing)) {
          s.file = existing.file;
        } else if (s.file.isNotEmpty && File('$songsDir${Platform.pathSeparator}${s.file}').existsSync()) {
          // dosya zaten klasörde
        } else {
          s.file = '';
          missing.add(s.name);
        }
      }
    }

    // Arka plan resmi
    final bg = incoming.face.bgImage;
    if (bg.isNotEmpty) {
      final bytes = imageFiles[bg];
      final safe = bg.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_');
      if (bytes != null && !safe.startsWith('.')) {
        await Directory(imagesDir).create(recursive: true);
        await File('$imagesDir${Platform.pathSeparator}$safe').writeAsBytes(bytes, flush: true);
        incoming.face.bgImage = safe;
      } else if (imagePath(bg) == null) {
        incoming.face.bgImage = '';
        if (incoming.face.bgStyle == 'image') incoming.face.bgStyle = 'gradient';
      }
    }

    _profile = incoming;
    await save();

    final display = data['displayPrefs'];
    if (display is Map) await _storage.importDisplayPrefs(Map<String, dynamic>.from(display));
    final school = data['school'];
    var schoolMsg = '';
    if (school is Map && !keepSchool) {
      await _storage.importSchoolData(Map<String, dynamic>.from(school));
      schoolMsg = ' Okul verileri (sınıflar, öğrenciler, ders programı) de yüklendi.';
    }

    final msg = StringBuffer('"${incoming.botName}" profili yüklendi: '
        '${incoming.qa.length} soru-cevap, ${incoming.announcements.length} duyuru, '
        '${incoming.songs.length} şarkı.$schoolMsg');
    if (missing.isNotEmpty) {
      msg.write(' Ses dosyası eksik şarkılar: ${missing.join(', ')}. Müzik ekranından dosyasını yükleyin.');
    }
    return ImportResult(true, msg.toString(), missing);
  }

  /// Duyurunun hangi günlerde çalıştığını kısa yazı olarak verir.
  static String daysLabel(List<int> days) {
    final sorted = [...days]..sort();
    if (sorted.length == 7) return 'Her gün';
    if (sorted.join(',') == '1,2,3,4,5') return 'Hafta içi';
    if (sorted.join(',') == '6,7') return 'Hafta sonu';
    if (sorted.isEmpty) return 'Hiçbir gün';
    return sorted.map((d) => ScheduleEntry.dayName(d).substring(0, 3)).join(', ');
  }
}
