import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/bot_profile.dart';
import '../../../models/default_chat.dart';
import '../../../models/face_config.dart';
import '../../../services/chat_service.dart';
import '../../../services/profile_service.dart';
import '../../../services/text_matcher.dart';
import 'common.dart';

/// Soru-cevap listesi: çocukların sorabileceği sorular ve robotun cevapları.
class QaScreen extends StatefulWidget {
  const QaScreen({super.key});

  @override
  State<QaScreen> createState() => _QaScreenState();
}

class _QaScreenState extends State<QaScreen> {
  final _search = TextEditingController();
  final _test = TextEditingController();
  String? _category;
  String _testResult = '';
  QaItem? _testItem;

  @override
  void dispose() {
    _search.dispose();
    _test.dispose();
    super.dispose();
  }

  void _runTest() {
    final p = context.read<ProfileService>().profile;
    final input = _test.text.trim();
    if (input.isEmpty) return;
    final m = bestMatch<QaItem>(input, p.qa.where((q) => q.enabled && q.afterId.isEmpty), (q) => q.questions,
        threshold: p.conversation.matchThreshold);
    setState(() {
      _testItem = m?.item;
      _testResult = m == null
          ? 'Eşleşme yok (hassasiyet %${(p.conversation.matchThreshold * 100).round()}). '
              'Ders programı veya "anlamadım" cevabına düşer.'
          : 'Eşleşti: "${m.matchedPhrase}" · benzerlik %${(m.score * 100).round()}\n'
              'Cevap: ${m.item.answers.isEmpty ? '(eylem: ${QaItem.actionLabels[m.item.action]})' : m.item.answers.first}';
    });
  }

  @override
  Widget build(BuildContext context) {
    final profiles = context.watch<ProfileService>();
    final p = profiles.profile;
    final q = TextMatcher.normalize(_search.text);
    final categories = <String>{for (final x in p.qa) x.category}.toList()..sort();
    final items = p.qa.where((x) {
      if (_category != null && x.category != _category) return false;
      if (q.isEmpty) return true;
      return [...x.questions, ...x.answers, x.category].any((s) => TextMatcher.normalize(s).contains(q));
    }).toList();

    return AdminPage(
      title: 'Soru-Cevap',
      floating: FloatingActionButton.extended(
        onPressed: () => _edit(context, QaItem(category: _category ?? 'Genel'), isNew: true),
        icon: const Icon(Icons.add_comment),
        label: const Text('Soru ekle'),
      ),
      children: [
        SectionCard(
          title: 'Dene',
          subtitle: 'Bir cümle yazın; robotun hangi cevabı seçeceğini görün.',
          icon: Icons.science,
          children: [
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _test,
                  decoration: const InputDecoration(hintText: 'ör. sen kimsin', border: OutlineInputBorder(), isDense: true),
                  onSubmitted: (_) => _runTest(),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: _runTest, child: const Text('Dene')),
            ]),
            if (_testResult.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(_testResult),
              if (_testItem != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    icon: const Icon(Icons.volume_up),
                    label: const Text('Robota söylet'),
                    onPressed: () => context.read<ChatService>().runQaItem(_testItem!),
                  ),
                ),
            ],
          ],
        ),
        SectionCard(
          title: 'Hazır sohbetler',
          subtitle: 'Selamlaşma, "nasılsın", tanışma, duygular, en sevdiklerim, hikâye gibi sıcak sohbetlerden '
              'bu listede olmayanları ekler. Aynı soruyu soran eski maddeler silinmez, yalnızca kapatılır.',
          icon: Icons.forum,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.playlist_add),
                label: const Text('Yeni hazır sohbetleri ekle'),
                onPressed: () async {
                  ({int added, int disabled})? r;
                  await profiles.update((pp) => r = mergeDefaultChat(pp));
                  if (!context.mounted || r == null) return;
                  showSnack(
                      context,
                      r!.added == 0
                          ? 'Hazır sohbetlerin hepsi zaten listede.'
                          : '${r!.added} sohbet eklendi'
                              '${r!.disabled > 0 ? ', aynı soruyu soran ${r!.disabled} eski madde kapatıldı' : ''}.');
                },
              ),
            ),
          ],
        ),
        TextField(
          controller: _search,
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Ara...', border: OutlineInputBorder()),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 4, children: [
          ChoiceChip(label: Text('Hepsi (${p.qa.length})'), selected: _category == null, onSelected: (_) => setState(() => _category = null)),
          for (final c in categories)
            ChoiceChip(
              label: Text('$c (${p.qa.where((x) => x.category == c).length})'),
              selected: _category == c,
              onSelected: (_) => setState(() => _category = c),
            ),
        ]),
        const SizedBox(height: 8),
        for (final item in items)
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: ListTile(
              onTap: () => _edit(context, item),
              title: Text(item.questions.isEmpty ? '(soru yok)' : item.questions.first,
                  style: TextStyle(fontWeight: FontWeight.w600, color: item.enabled ? null : Colors.grey)),
              subtitle: Text(
                [
                  if (item.afterId.isNotEmpty) '↳ ${_parentLabel(p, item.afterId)} sorusunun devamı',
                  if (item.questions.length > 1) '+${item.questions.length - 1} söyleniş',
                  if (item.answers.isNotEmpty) '→ ${item.answers.first}',
                  if (item.action != 'none') '⚙ ${QaItem.actionLabels[item.action]}',
                ].join('  '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Switch(
                value: item.enabled,
                onChanged: (v) {
                  item.enabled = v;
                  profiles.save();
                },
              ),
            ),
          ),
        if (items.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Text('Bulunamadı', textAlign: TextAlign.center)),
      ],
    );
  }

  Future<void> _edit(BuildContext context, QaItem original, {bool isNew = false}) =>
      editQaItem(context, original, isNew: isNew);
}

String _parentLabel(BotProfile p, String id) {
  for (final x in p.qa) {
    if (x.id == id) return '"${x.questions.isEmpty ? x.id : x.questions.first}"';
  }
  return '(silinmiş madde)';
}

/// Soru-cevap düzenleyicisini açar; kaydedilirse profile yazar. Kaydedildiyse true döner.
Future<bool> editQaItem(BuildContext context, QaItem original, {bool isNew = false}) async {
  final p = context.read<ProfileService>().profile;
  final result = await Navigator.push<({QaItem item, bool delete})>(
    context,
    MaterialPageRoute(
      builder: (_) => _QaEditor(
        item: QaItem.fromJson(original.toJson()),
        isNew: isNew,
        categories: <String>{for (final x in p.qa) x.category}.toList()..sort(),
        parents: [
          for (final x in p.qa)
            if (x.id != original.id && x.questions.isNotEmpty) (id: x.id, label: x.questions.first),
        ],
      ),
    ),
  );
  if (result == null || !context.mounted) return false;
  await context.read<ProfileService>().update((pp) {
    final i = pp.qa.indexWhere((x) => x.id == original.id);
    if (result.delete) {
      if (i >= 0) pp.qa.removeAt(i);
    } else if (i >= 0) {
      pp.qa[i] = result.item;
    } else {
      pp.qa.add(result.item);
    }
  });
  return !result.delete;
}

class _QaEditor extends StatefulWidget {
  final QaItem item;
  final bool isNew;
  final List<String> categories;
  final List<({String id, String label})> parents;
  const _QaEditor({required this.item, required this.isNew, required this.categories, required this.parents});

  @override
  State<_QaEditor> createState() => _QaEditorState();
}

class _QaEditorState extends State<_QaEditor> {
  QaItem get q => widget.item;
  late final _category = TextEditingController(text: q.category);

  @override
  void dispose() {
    _category.dispose();
    super.dispose();
  }

  void _done() {
    q.category = _category.text.trim().isEmpty ? 'Genel' : _category.text.trim();
    if (q.questions.isEmpty) {
      showSnack(context, 'En az bir soru yazın', error: true);
      return;
    }
    if (q.answers.isEmpty && const ['none', 'tellTime', 'tellDate', 'tellDay'].contains(q.action)) {
      showSnack(context, 'En az bir cevap yazın', error: true);
      return;
    }
    Navigator.pop(context, (item: q, delete: false));
  }

  @override
  Widget build(BuildContext context) {
    final profiles = context.watch<ProfileService>();
    final songs = profiles.profile.songs;
    return AdminPage(
      title: widget.isNew ? 'Yeni soru' : 'Soruyu düzenle',
      actions: [
        if (!widget.isNew)
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final nav = Navigator.of(context);
              if (await confirmDialog(context, 'Silinsin mi?', 'Bu soru-cevap silinecek.', ok: 'Sil')) {
                nav.pop((item: q, delete: true));
              }
            },
          ),
        IconButton(icon: const Icon(Icons.check), onPressed: _done),
      ],
      children: [
        SectionCard(title: 'Soru', icon: Icons.record_voice_over, children: [
          LinesField(
            label: 'Çocuk ne der?',
            hint: 'Her satıra bir söyleniş. Ör: Sen kimsin / Kimsin sen / Adın ne. '
                'Birebir aynı olması gerekmez, benzer cümleler de tanınır.',
            lines: q.questions,
            onChanged: (l) => q.questions = l,
          ),
        ]),
        SectionCard(title: 'Cevap', icon: Icons.chat, children: [
          LinesField(
            label: 'Robot ne desin?',
            hint: 'Her satıra bir cevap; her seferinde rastgele biri seçilir. {ad}, {saat}, {gün}, {tarih}, {selam} yazılabilir.',
            lines: q.answers,
            onChanged: (l) => q.answers = l,
          ),
          DropdownButtonFormField<String>(
            value: emotionFromName(q.emotion, Emotion.happy).name,
            decoration: const InputDecoration(labelText: 'Yüz ifadesi'),
            items: [
              for (final e in Emotion.values) DropdownMenuItem(value: e.name, child: Text(emotionLabels[e] ?? e.name)),
            ],
            onChanged: (v) => setState(() => q.emotion = v ?? 'happy'),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: QaItem.actionLabels.containsKey(q.action) ? q.action : 'none',
            decoration: const InputDecoration(labelText: 'Cevaptan sonra / yerine yapılacak'),
            items: [
              for (final e in QaItem.actionLabels.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
            ],
            onChanged: (v) => setState(() => q.action = v ?? 'none'),
          ),
          if (q.action == 'playSong')
            DropdownButtonFormField<String>(
              value: songs.any((s) => s.id == q.actionArg) ? q.actionArg : null,
              decoration: const InputDecoration(labelText: 'Hangi şarkı', helperText: 'Boşsa ilk şarkı çalar.'),
              items: [for (final s in songs) DropdownMenuItem(value: s.id, child: Text(s.name))],
              onChanged: (v) => setState(() => q.actionArg = v ?? ''),
            ),
          if (q.action == 'countdown') ...[
            Row(children: [
              const Expanded(child: Text('Hangi güne kadar sayılsın?')),
              TextButton.icon(
                icon: const Icon(Icons.event),
                label: Text(q.actionArg.isEmpty ? 'Tarih seç' : q.actionArg),
                onPressed: () async {
                  final now = DateTime.now();
                  final init = DateTime.tryParse(q.actionArg) ?? now.add(const Duration(days: 30));
                  final d = await showDatePicker(
                    context: context,
                    initialDate: init.isBefore(now) ? now : init,
                    firstDate: DateTime(now.year, now.month, now.day),
                    lastDate: DateTime(now.year + 5),
                  );
                  if (d != null) {
                    setState(() => q.actionArg =
                        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}');
                  }
                },
              ),
            ]),
            const Text('Cevapta {kalan} yazın, örneğin: "Karne gününe {kalan} kaldı!"',
                style: TextStyle(fontSize: 12, color: Colors.black54)),
          ],
        ]),
        SectionCard(title: 'Diğer', icon: Icons.tune, children: [
          Autocomplete<String>(
            initialValue: TextEditingValue(text: _category.text),
            optionsBuilder: (v) => widget.categories.where((c) => c.toLowerCase().contains(v.text.toLowerCase())),
            onSelected: (v) => _category.text = v,
            fieldViewBuilder: (ctx, ctrl, focus, onSubmit) {
              ctrl.addListener(() => _category.text = ctrl.text);
              return TextField(
                controller: ctrl,
                focusNode: focus,
                decoration: const InputDecoration(labelText: 'Kategori'),
              );
            },
          ),
          DropdownButtonFormField<String>(
            isExpanded: true,
            value: widget.parents.any((x) => x.id == q.afterId) ? q.afterId : '',
            decoration: const InputDecoration(
              labelText: 'Sohbetin devamı mı?',
              helperText: 'Seçilirse bu soru yalnızca o cevaptan hemen sonra geçerli olur. '
                  'Ör. robot "Sen nasılsın?" dedikten sonra "iyiyim".',
              helperMaxLines: 3,
            ),
            items: [
              const DropdownMenuItem(value: '', child: Text('Hayır, her zaman geçerli')),
              for (final x in widget.parents)
                DropdownMenuItem(value: x.id, child: Text('"${x.label}" cevabından sonra', overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => setState(() => q.afterId = v ?? ''),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Açık'),
            value: q.enabled,
            onChanged: (v) => setState(() => q.enabled = v),
          ),
        ]),
        FilledButton.icon(onPressed: _done, icon: const Icon(Icons.check), label: const Text('Tamam')),
      ],
    );
  }
}
