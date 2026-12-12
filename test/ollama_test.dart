import 'dart:convert';
import 'dart:io';

import 'package:bot_ders/models/bot_profile.dart';
import 'package:bot_ders/services/ollama_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('adres düzeltilir', () {
    expect(OllamaService.baseUri('localhost').toString(), 'http://localhost:11434');
    expect(OllamaService.baseUri('192.168.1.5:11434').port, 11434);
    expect(OllamaService.baseUri('http://pc:8000').port, 8000);
  });

  test('model yalnızca adını ve yazılan bilgileri bilir', () {
    final s = AiChatSettings(info: 'İz Akademi\'de çalışıyorsun.');
    final msgs = OllamaService.buildMessages('İZCAN', s, const [], 'Merhaba');
    expect(msgs.first['role'], 'system');
    expect(msgs.first['content'], contains('Senin adın İZCAN.'));
    expect(msgs.first['content'], contains('İz Akademi'));
    expect(msgs.last, {'role': 'user', 'content': 'Merhaba'});
    final empty = OllamaService.systemPrompt('İZCAN', AiChatSettings());
    expect(empty, contains('Adın dışında sana özel bir bilgi verilmedi.'));
  });

  test('geçmiş sınırlanır', () {
    final h = [for (var i = 0; i < 20; i++) {'role': i.isEven ? 'user' : 'assistant', 'content': '$i'}];
    final msgs = OllamaService.buildMessages('A', AiChatSettings(historyTurns: 2), h, 'son');
    expect(msgs.length, 1 + 4 + 1);
    expect(msgs[1]['content'], '16');
    expect(OllamaService.buildMessages('A', AiChatSettings(historyTurns: 0), h, 'x').length, 2);
  });

  test('cevap sesli okunacak hale gelir', () {
    expect(OllamaService.cleanReply('<think>uzun düşünce</think>\n**Merhaba!** 😊 Ben İzcan.'), 'Merhaba! Ben İzcan.');
    expect(OllamaService.cleanReply('- elma\n- armut'), 'elma armut');
    expect(OllamaService.cutToSentence('Kediler miyavlar. Köpekler de havla'), 'Kediler miyavlar.');
  });

  test('yapay zekâ modunda diğer özellikler kapanır, ayarlar korunur', () {
    final p = BotProfile();
    p.features['music'] = true;
    p.features['autoListen'] = true;
    BotProfile.aiSupported = true;
    p.ai.enabled = true;
    expect(p.aiActive, isFalse); // model seçilmedi
    p.ai.model = 'gemma3:4b';
    expect(p.aiActive, isTrue);
    expect(p.feature('music'), isFalse);
    expect(p.featureSetting('music'), isTrue);
    expect(p.feature('autoListen'), isTrue);
    BotProfile.aiSupported = false;
    expect(p.aiActive, isFalse);
    expect(p.feature('music'), isTrue);
    final again = BotProfile.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>);
    expect(again.ai.model, 'gemma3:4b');
    expect(again.ai.enabled, isTrue);
  });

  test('sahte Ollama sunucusuyla model listesi ve sohbet', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    Map<String, dynamic>? lastBody;
    server.listen((req) async {
      if (req.uri.path == '/api/tags') {
        req.response.write(jsonEncode({'models': [{'name': 'qwen2.5:3b'}, {'name': 'gemma3:4b'}]}));
      } else if (req.uri.path == '/api/chat') {
        lastBody = jsonDecode(await utf8.decoder.bind(req).join()) as Map<String, dynamic>;
        req.response.write(jsonEncode({'message': {'role': 'assistant', 'content': 'Merhaba, ben **İZCAN**!'}, 'done_reason': 'stop'}));
      }
      await req.response.close();
    });
    final host = 'http://127.0.0.1:${server.port}';
    expect(await OllamaService.listModels(host), ['gemma3:4b', 'qwen2.5:3b']);
    final r = await OllamaService.chat(
        botName: 'İZCAN', settings: AiChatSettings(host: host, model: 'gemma3:4b'), history: const [], userText: 'Selam');
    expect(r, 'Merhaba, ben İZCAN!');
    expect(lastBody!['model'], 'gemma3:4b');
    expect(lastBody!['stream'], false);
    await server.close(force: true);
  });

  test('Ollama kapalıysa anlaşılır hata', () async {
    expect(() => OllamaService.listModels('http://127.0.0.1:1'), throwsA(isA<OllamaException>()));
  });
}
