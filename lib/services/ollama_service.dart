import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/bot_profile.dart';

/// Ollama'ya bağlanamama, model yok gibi durumlar.
class OllamaException implements Exception {
  final String message;
  OllamaException(this.message);
  @override
  String toString() => message;
}

/// Bilgisayarda çalışan Ollama sunucusuyla konuşur (yalnızca yerel ağ / bu bilgisayar).
class OllamaService {
  /// "localhost:11434" gibi yazılanları tam adrese çevirir.
  static Uri baseUri(String host) {
    var h = host.trim();
    if (h.isEmpty) h = 'http://localhost:11434';
    if (!h.contains('://')) h = 'http://$h';
    final u = Uri.parse(h);
    return u.replace(port: u.hasPort ? u.port : 11434, path: '');
  }

  static Future<dynamic> _request(String method, Uri uri, {Object? body, Duration timeout = const Duration(seconds: 10)}) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    try {
      final req = await client.openUrl(method, uri).timeout(timeout);
      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.add(utf8.encode(jsonEncode(body)));
      }
      final res = await req.close().timeout(timeout);
      final text = await res.transform(utf8.decoder).join().timeout(timeout);
      if (res.statusCode != 200) {
        String msg = text;
        try {
          msg = (jsonDecode(text) as Map)['error']?.toString() ?? text;
        } catch (_) {}
        throw OllamaException('Ollama hata verdi (${res.statusCode}): $msg');
      }
      return jsonDecode(text);
    } on OllamaException {
      rethrow;
    } on TimeoutException {
      throw OllamaException('Ollama zamanında cevap vermedi.');
    } on SocketException {
      throw OllamaException('Ollama\'ya bağlanılamadı. Ollama açık mı? (${uri.host}:${uri.port})');
    } on HttpException catch (e) {
      throw OllamaException('Ollama bağlantı hatası: ${e.message}');
    } on FormatException {
      throw OllamaException('Ollama\'dan anlaşılmayan bir cevap geldi.');
    } finally {
      client.close(force: true);
    }
  }

  /// Kurulu modellerin adları.
  static Future<List<String>> listModels(String host) async {
    final j = await _request('GET', baseUri(host).replace(path: '/api/tags'));
    final models = (j is Map && j['models'] is List) ? j['models'] as List : const [];
    final names = [
      for (final m in models)
        if (m is Map && m['name'] is String) m['name'] as String
    ]..sort();
    return names;
  }

  /// Modele verilen sistem talimatı: yalnızca botun adı, konuşma kuralları ve yazılan bilgiler.
  static String systemPrompt(String botName, AiChatSettings s) {
    final b = StringBuffer()
      ..writeln('Senin adın $botName.')
      ..writeln(s.style.trim());
    final info = s.info.trim();
    if (info.isNotEmpty) {
      b
        ..writeln()
        ..writeln('Bildiğin bilgiler:')
        ..writeln(info);
    } else {
      b.writeln('Adın dışında sana özel bir bilgi verilmedi.');
    }
    return b.toString().trim();
  }

  /// Ollama /api/chat için mesaj listesi.
  static List<Map<String, String>> buildMessages(
      String botName, AiChatSettings s, List<Map<String, String>> history, String userText) {
    final keep = s.historyTurns * 2;
    final h = keep <= 0 ? const <Map<String, String>>[] : (history.length > keep ? history.sublist(history.length - keep) : history);
    return [
      {'role': 'system', 'content': systemPrompt(botName, s)},
      ...h,
      {'role': 'user', 'content': userText},
    ];
  }

  /// Sesli okunacak hale getirir: düşünme bölümü, markdown işaretleri, emoji ve bağlantılar çıkar.
  static String cleanReply(String text) {
    var t = text.replaceAll(RegExp(r'<think>[\s\S]*?</think>', caseSensitive: false), '');
    t = t.replaceAll(RegExp(r'<think>[\s\S]*$', caseSensitive: false), ''); // kapanmamış düşünme
    t = t.replaceAll(RegExp(r'```[\s\S]*?```'), ' ');
    t = t.replaceAll(RegExp(r'https?://\S+'), '');
    t = t.replaceAll(RegExp(r'^\s*#{1,6}\s*', multiLine: true), '');
    t = t.replaceAll(RegExp(r'^\s*([-*•]|\d+[.)])\s+', multiLine: true), '');
    t = t.replaceAll(RegExp(r'[*_`~#>|]'), '');
    t = t.replaceAll(
        RegExp(r'[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{FE0F}\u{200D}\u{2B00}-\u{2BFF}]', unicode: true), '');
    t = t.replaceAll(RegExp(r'\s*\n+\s*'), ' ');
    t = t.replaceAll(RegExp(r'\s{2,}'), ' ');
    return t.trim();
  }

  /// Modelden cevap ister. Hata olursa OllamaException fırlatır.
  static Future<String> chat({
    required String botName,
    required AiChatSettings settings,
    required List<Map<String, String>> history,
    required String userText,
  }) async {
    final uri = baseUri(settings.host).replace(path: '/api/chat');
    final body = <String, dynamic>{
      'model': settings.model,
      'messages': buildMessages(botName, settings, history, userText),
      'stream': false,
      'think': false,
      'keep_alive': '30m',
      'options': {
        'temperature': settings.temperature,
        'num_predict': settings.maxTokens,
      },
    };
    final timeout = Duration(seconds: settings.timeoutSec);
    dynamic j;
    try {
      j = await _request('POST', uri, body: body, timeout: timeout);
    } on OllamaException catch (e) {
      // Eski Ollama sürümleri ya da düşünme desteklemeyen modeller "think" alanını reddedebilir.
      if (!e.message.toLowerCase().contains('think')) rethrow;
      body.remove('think');
      j = await _request('POST', uri, body: body, timeout: timeout);
    }
    final content = (j is Map && j['message'] is Map) ? (j['message']['content'] ?? '').toString() : '';
    var reply = cleanReply(content);
    if (j is Map && j['done_reason'] == 'length') reply = cutToSentence(reply);
    return reply;
  }

  /// Uzunluk sınırında yarım kalan cevabı son tam cümlede keser.
  static String cutToSentence(String t) {
    final m = RegExp(r'^[\s\S]*[.!?…]').firstMatch(t);
    return (m == null || m.group(0)!.trim().length < 8) ? t : m.group(0)!.trim();
  }
}
