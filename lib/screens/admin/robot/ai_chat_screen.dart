import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/bot_profile.dart';
import '../../../services/chat_service.dart';
import '../../../services/ollama_service.dart';
import '../../../services/profile_service.dart';
import '../../../services/voice_service.dart';
import 'common.dart';

/// Yapay zekâ sohbet modu (bilgisayar sürümü, Ollama).
class AiChatScreen extends StatefulWidget {
  const AiChatScreen({super.key});

  @override
  State<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends State<AiChatScreen> {
  late final TextEditingController _host, _model, _info, _style, _offline, _test;
  List<String> _models = [];
  String _status = '';
  bool _statusOk = false;
  bool _loading = false;
  String _testReply = '';

  AiChatSettings get _s => context.read<ProfileService>().profile.ai;

  @override
  void initState() {
    super.initState();
    final s = context.read<ProfileService>().profile.ai;
    _host = TextEditingController(text: s.host);
    _model = TextEditingController(text: s.model);
    _info = TextEditingController(text: s.info);
    _style = TextEditingController(text: s.style);
    _offline = TextEditingController(text: s.offlineMessage);
    _test = TextEditingController(text: 'Merhaba, sen kimsin?');
    if (BotProfile.aiSupported) WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  @override
  void dispose() {
    for (final c in [_host, _model, _info, _style, _offline, _test]) {
      c.dispose();
    }
    super.dispose();
  }

  void _changed() {
    context.read<ProfileService>().touch();
    context.read<ChatService>().resetAiHistory();
    setState(() {});
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _status = 'Ollama\'ya bağlanılıyor...';
    });
    try {
      final m = await OllamaService.listModels(_s.host);
      if (!mounted) return;
      setState(() {
        _models = m;
        _statusOk = true;
        _status = m.isEmpty
            ? 'Ollama açık ama kurulu model yok. Örneğin komut satırında: ollama pull llama3.2'
            : 'Ollama açık, ${m.length} model bulundu.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _models = [];
        _statusOk = false;
        _status = e.toString();
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _runTest({bool speak = false}) async {
    if (_s.model.trim().isEmpty) {
      setState(() => _testReply = 'Önce bir model seçin.');
      return;
    }
    setState(() {
      _loading = true;
      _testReply = 'Düşünüyor...';
    });
    final p = context.read<ProfileService>().profile;
    final voice = context.read<VoiceService>();
    try {
      final r = await OllamaService.chat(botName: p.botName, settings: p.ai, history: const [], userText: _test.text);
      if (!mounted) return;
      setState(() => _testReply = r.isEmpty ? '(boş cevap)' : r);
      if (speak && r.isNotEmpty) voice.speak(r);
    } catch (e) {
      if (mounted) setState(() => _testReply = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profiles = context.watch<ProfileService>();
    final s = profiles.profile.ai;
    final hint = const TextStyle(color: Colors.black54, fontSize: 13);
    return AdminPage(
      title: 'Yapay Zekâ Sohbeti',
      children: [
        if (!BotProfile.aiSupported)
          const Card(
            color: Color(0xFFFFF3E0),
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text('Bu özellik yalnızca bilgisayar (Windows) sürümünde çalışır. Buradaki ayarlar profille birlikte '
                  'kaydedilir; profili bilgisayara aktarınca kullanılabilir.'),
            ),
          ),
        SectionCard(
          title: 'Yapay zekâ ile konuş',
          subtitle: 'Açıkken ve model seçiliyken robot yalnızca yapay zekâ ile konuşur. Soru-cevap, oyunlar, duyurular, '
              'müzik gibi diğer özellikler bu sürede çalışmaz. Dinleme, isimle uyandırma ve ekran ayarları aynen kalır.',
          icon: Icons.psychology,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Yapay zekâ sohbet modu'),
              subtitle: Text(s.model.isEmpty ? 'Önce aşağıdan bir model seçin.' : 'Model: ${s.model}'),
              value: s.enabled,
              onChanged: (v) {
                s.enabled = v;
                _changed();
              },
            ),
          ],
        ),
        SectionCard(title: 'Ollama bağlantısı', icon: Icons.lan, children: [
          TextField(
            controller: _host,
            decoration: const InputDecoration(
                labelText: 'Ollama adresi', hintText: 'http://localhost:11434', border: OutlineInputBorder()),
            onChanged: (v) {
              s.host = v.trim().isEmpty ? 'http://localhost:11434' : v.trim();
              _changed();
            },
          ),
          const SizedBox(height: 8),
          Row(children: [
            FilledButton.icon(
              onPressed: _loading || !BotProfile.aiSupported ? null : _refresh,
              icon: const Icon(Icons.refresh),
              label: const Text('Modelleri getir'),
            ),
            const SizedBox(width: 12),
            if (_loading) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
          ]),
          if (_status.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(_status, style: TextStyle(color: _statusOk ? Colors.green.shade800 : Colors.red.shade800)),
          ],
          const SizedBox(height: 10),
          if (_models.isNotEmpty)
            DropdownButtonFormField<String>(
              value: _models.contains(s.model) ? s.model : null,
              decoration: const InputDecoration(labelText: 'Model', border: OutlineInputBorder()),
              items: [for (final m in _models) DropdownMenuItem(value: m, child: Text(m))],
              onChanged: (v) {
                if (v == null) return;
                s.model = v;
                _model.text = v;
                _changed();
              },
            ),
          const SizedBox(height: 8),
          TextField(
            controller: _model,
            decoration: const InputDecoration(
                labelText: 'Model adı (elle de yazılabilir)', hintText: 'örn. llama3.2:3b', border: OutlineInputBorder()),
            onChanged: (v) {
              s.model = v.trim();
              _changed();
            },
          ),
          const SizedBox(height: 6),
          Text('Ollama\'yı ollama.com adresinden kurup bir model indirin (örn. "ollama pull gemma3:4b"). '
              'Türkçe için gemma3, qwen2.5 ya da llama3.1 ailesinden bir model iyi sonuç verir.', style: hint),
        ]),
        SectionCard(
          title: 'Yapay zekânın bildikleri',
          subtitle: 'Model yalnızca robotun adını ve buraya yazılanları bilir. Okul, öğretmenler, saatler gibi '
              'bilmesini istediğiniz şeyleri yazın. Boş bırakılabilir.',
          icon: Icons.menu_book,
          children: [
            TextField(
              controller: _info,
              minLines: 5,
              maxLines: 14,
              decoration: const InputDecoration(
                  hintText: 'Örn. İz Akademi\'de çalışan bir robotsun. Okulumuzda 3 sınıf var...', border: OutlineInputBorder()),
              onChanged: (v) {
                s.info = v;
                _changed();
              },
            ),
          ],
        ),
        SectionCard(
          title: 'Konuşma kuralları',
          subtitle: 'Çocuklarla nasıl konuşacağı. Varsayılan: kısa, sade ve çocuklara uygun cevaplar.',
          icon: Icons.rule,
          children: [
            TextField(
              controller: _style,
              minLines: 4,
              maxLines: 12,
              decoration: const InputDecoration(border: OutlineInputBorder()),
              onChanged: (v) {
                s.style = v.trim().isEmpty ? AiChatSettings.defaultStyle : v;
                _changed();
              },
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () {
                  s.style = AiChatSettings.defaultStyle;
                  _style.text = s.style;
                  _changed();
                },
                child: const Text('Varsayılana dön'),
              ),
            ),
            LabeledSlider(
              label: 'Yaratıcılık',
              value: s.temperature,
              min: 0,
              max: 1.2,
              divisions: 12,
              format: (v) => v.toStringAsFixed(1),
              onChanged: (v) {
                s.temperature = v;
                _changed();
              },
            ),
            LabeledSlider(
              label: 'En uzun cevap',
              value: s.maxTokens.toDouble(),
              min: 40,
              max: 600,
              divisions: 28,
              format: (v) => '${v.round()} parça',
              onChanged: (v) {
                s.maxTokens = v.round();
                _changed();
              },
            ),
            LabeledSlider(
              label: 'Hatırladığı konuşma',
              value: s.historyTurns.toDouble(),
              min: 0,
              max: 20,
              divisions: 20,
              format: (v) => v < 1 ? 'hatırlamaz' : 'son ${v.round()} soru-cevap',
              onChanged: (v) {
                s.historyTurns = v.round();
                _changed();
              },
            ),
            LabeledSlider(
              label: 'Sessizlikten sonra unut',
              value: s.forgetAfterMin.toDouble(),
              min: 1,
              max: 30,
              divisions: 29,
              format: (v) => '${v.round()} dk',
              onChanged: (v) {
                s.forgetAfterMin = v.round();
                _changed();
              },
            ),
            LabeledSlider(
              label: 'En fazla bekleme',
              value: s.timeoutSec.toDouble(),
              min: 10,
              max: 180,
              divisions: 34,
              format: (v) => '${v.round()} sn',
              onChanged: (v) {
                s.timeoutSec = v.round();
                _changed();
              },
            ),
            TextField(
              controller: _offline,
              decoration: const InputDecoration(
                  labelText: 'Yapay zekâya ulaşılamayınca söylenecek', border: OutlineInputBorder()),
              onChanged: (v) {
                s.offlineMessage = v.trim().isEmpty ? AiChatSettings.defaultOfflineMessage : v;
                _changed();
              },
            ),
          ],
        ),
        SectionCard(title: 'Dene', icon: Icons.chat, children: [
          TextField(
            controller: _test,
            decoration: const InputDecoration(labelText: 'Soru', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            OutlinedButton.icon(
              onPressed: _loading || !BotProfile.aiSupported ? null : () => _runTest(),
              icon: const Icon(Icons.send),
              label: const Text('Sor'),
            ),
            OutlinedButton.icon(
              onPressed: _loading || !BotProfile.aiSupported ? null : () => _runTest(speak: true),
              icon: const Icon(Icons.volume_up),
              label: const Text('Sor ve seslendir'),
            ),
          ]),
          if (_testReply.isNotEmpty) ...[
            const SizedBox(height: 8),
            SelectableText(_testReply),
          ],
        ]),
        const SizedBox(height: 30),
      ],
    );
  }
}
