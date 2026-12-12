import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/bot_profile.dart';
import '../../../services/chat_service.dart';
import '../../../services/profile_service.dart';
import 'common.dart';

/// Bilgi yarışması, bilmeceler ve matematik oyunu.
class GamesScreen extends StatefulWidget {
  const GamesScreen({super.key});

  @override
  State<GamesScreen> createState() => _GamesScreenState();
}

class _GamesScreenState extends State<GamesScreen> {
  String? _category;

  @override
  Widget build(BuildContext context) {
    final profiles = context.watch<ProfileService>();
    final p = profiles.profile;
    final g = p.games;
    final chat = context.read<ChatService>();
    final categories = <String>{'Bilgi', 'Bilmece', for (final q in p.quiz) q.category}.toList()..sort();
    final items = p.quiz.where((q) => _category == null || q.category == _category).toList();

    return AdminPage(
      title: 'Oyunlar',
      floating: FloatingActionButton.extended(
        onPressed: () => _edit(context, QuizQuestion(category: _category ?? 'Bilgi'), isNew: true),
        icon: const Icon(Icons.add),
        label: const Text('Soru ekle'),
      ),
      children: [
        if (!p.feature('quiz'))
          const Card(
            color: Color(0xFFFFF3E0),
            child: Padding(
              padding: EdgeInsets.all(12),
              child: Text('"Bilgi yarışması ve bilmeceler" özelliği kapalı. Özellikler ekranından açabilirsiniz.'),
            ),
          ),
        SectionCard(
          title: 'Dene',
          subtitle: 'Çocuklar "yarışma yapalım", "bilmece sor", "matematik sorusu sor" diyerek başlatır; "yeter" deyince biter, '
              '"bilmiyorum" deyince cevabı söyler. Yanlışta bir hak daha verir.',
          icon: Icons.play_circle,
          children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.icon(onPressed: () => chat.startQuiz(), icon: const Icon(Icons.emoji_events), label: const Text('Yarışma')),
              FilledButton.tonalIcon(
                  onPressed: () => chat.startQuiz(category: 'Bilmece', count: 1),
                  icon: const Icon(Icons.psychology),
                  label: const Text('Bilmece')),
              FilledButton.tonalIcon(
                  onPressed: () => chat.startQuiz(mathOnly: true), icon: const Icon(Icons.calculate), label: const Text('Matematik')),
              if (p.feature('guessGame'))
                FilledButton.tonalIcon(
                    onPressed: () => chat.startGuessGame(), icon: const Icon(Icons.pin), label: const Text('Sayı tahmini')),
            ]),
          ],
        ),
        SectionCard(title: 'Yarışma ayarları', icon: Icons.tune, children: [
          LabeledSlider(
            label: 'Bir oyunda soru sayısı',
            value: g.quizLength.toDouble(),
            min: 1,
            max: 15,
            divisions: 14,
            format: (v) => '${v.round()}',
            onChanged: (v) {
              g.quizLength = v.round();
              profiles.touch();
            },
          ),
          LabeledSlider(
            label: 'Cevap gelmezse soruyu tekrarla',
            value: g.repeatAfterSec.toDouble(),
            min: 0,
            max: 120,
            divisions: 24,
            format: (v) => v < 1 ? 'kapalı' : '${v.round()} sn sonra',
            onChanged: (v) {
              g.repeatAfterSec = v.round();
              profiles.touch();
            },
          ),
          LabeledSlider(
            label: 'Kimse oynamazsa oyundan çık',
            value: g.idleExitSec.toDouble(),
            min: 20,
            max: 600,
            divisions: 58,
            format: (v) => v < 60 ? '${v.round()} sn' : '${(v / 60).toStringAsFixed(v % 60 == 0 ? 0 : 1)} dk',
            onChanged: (v) {
              g.idleExitSec = v.round();
              profiles.touch();
            },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Araya matematik soruları kat'),
            subtitle: const Text('Kendisi üretir, listede yazmanız gerekmez.'),
            value: g.includeMath,
            onChanged: (v) {
              g.includeMath = v;
              profiles.touch();
            },
          ),
          LabeledSlider(
            label: 'Matematikte en büyük sayı',
            value: g.mathMax.toDouble(),
            min: 5,
            max: 100,
            divisions: 19,
            format: (v) => '${v.round()}',
            onChanged: (v) {
              g.mathMax = v.round();
              profiles.touch();
            },
          ),
          Wrap(spacing: 8, children: [
            for (final op in const [('+', 'Toplama'), ('-', 'Çıkarma'), ('x', 'Çarpma')])
              FilterChip(
                label: Text(op.$2),
                selected: g.mathOps.contains(op.$1),
                onSelected: (v) {
                  setState(() {
                    if (v) {
                      g.mathOps.add(op.$1);
                    } else if (g.mathOps.length > 1) {
                      g.mathOps.remove(op.$1);
                    }
                  });
                  profiles.touch();
                },
              ),
          ]),
        ]),
        SectionCard(
          title: 'Sayı tahmin oyunu',
          subtitle: 'Çocuk "sayı tahmin oyunu oynayalım" der. Robot bir sayı tutar, "daha büyük / daha küçük" diye ipucu verir.',
          icon: Icons.pin,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Sayı tahmin oyunu açık'),
              value: p.featureSetting('guessGame'),
              onChanged: (v) => profiles.update((pp) => pp.features['guessGame'] = v),
            ),
            LabeledSlider(
              label: 'En büyük sayı',
              value: g.guessMax.toDouble().clamp(5, 100),
              min: 5,
              max: 100,
              divisions: 19,
              format: (v) => '${v.round()}',
              onChanged: (v) {
                g.guessMax = v.round();
                profiles.touch();
              },
            ),
          ],
        ),
        SectionCard(title: 'Oyun cümleleri', icon: Icons.record_voice_over, children: [
          LinesField(label: 'Oyunu başlatan sözler', lines: g.startWords, minLines: 2, hint: 'Çocuk bunlardan birini söyleyince yarışma başlar.',
              onChanged: (l) {
            g.startWords = l;
            profiles.touch();
          }),
          LinesField(label: 'Oyunu bitiren sözler', lines: g.stopWords, minLines: 2, hint: 'Her satıra bir tane.', onChanged: (l) {
            g.stopWords = l;
            profiles.touch();
          }),
          LinesField(label: 'Soruyu tekrar ettiren sözler', lines: g.repeatWords, minLines: 2, hint: 'Örn. "tekrar et", "anlamadım". Deneme hakkından sayılmaz.',
              onChanged: (l) {
            g.repeatWords = l;
            profiles.touch();
          }),
          LinesField(label: '"Bilmiyorum" sözleri', lines: g.passWords, minLines: 2, hint: 'Söylenince doğru cevabı açıklar.',
              onChanged: (l) {
            g.passWords = l;
            profiles.touch();
          }),
          LinesField(label: 'Doğru cevapta', lines: g.correctReplies, minLines: 2, onChanged: (l) {
            g.correctReplies = l;
            profiles.touch();
          }),
          LinesField(label: 'Yanlış cevapta', lines: g.wrongReplies, minLines: 2, onChanged: (l) {
            g.wrongReplies = l;
            profiles.touch();
          }),
          LinesField(
              label: 'Oyun sonunda',
              lines: g.endPhrases,
              minLines: 2,
              hint: '{dogru} = bildiği soru sayısı, {toplam} = sorulan soru sayısı.',
              onChanged: (l) {
                g.endPhrases = l;
                profiles.touch();
              }),
        ]),
        SectionCard(
          title: 'Sorular ve bilmeceler (${p.quiz.length})',
          subtitle: 'Kategorisi "Bilmece" olanlar "bilmece sor" denince sorulur. Bir sorunun birden fazla doğru cevabı olabilir.',
          icon: Icons.quiz,
          children: [
            Wrap(spacing: 6, children: [
              ChoiceChip(label: const Text('Hepsi'), selected: _category == null, onSelected: (_) => setState(() => _category = null)),
              for (final c in categories)
                ChoiceChip(label: Text(c), selected: _category == c, onSelected: (_) => setState(() => _category = c)),
            ]),
            const SizedBox(height: 8),
            for (final q in items)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(q.category == 'Bilmece' ? Icons.psychology : Icons.quiz,
                    color: q.enabled ? kAdminBlue : Colors.black26),
                title: Text(q.question, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text('${q.category} · Cevap: ${q.answers.join(' / ')}', maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: Switch(
                  value: q.enabled,
                  onChanged: (v) {
                    q.enabled = v;
                    profiles.touch();
                  },
                ),
                onTap: () => _edit(context, q),
              ),
            if (items.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('Henüz soru yok.')),
          ],
        ),
        const SizedBox(height: 70),
      ],
    );
  }

  Future<void> _edit(BuildContext context, QuizQuestion original, {bool isNew = false}) async {
    final item = QuizQuestion.fromJson(original.toJson());
    final question = TextEditingController(text: item.question);
    final category = TextEditingController(text: item.category);
    final explanation = TextEditingController(text: item.explanation);
    var answers = [...item.answers];
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isNew ? 'Yeni soru' : 'Soruyu düzenle'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                controller: category,
                decoration: const InputDecoration(labelText: 'Kategori (Bilgi, Bilmece, ...)', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: question,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'Soru', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 10),
              LinesField(
                label: 'Doğru cevaplar',
                lines: answers,
                minLines: 2,
                hint: 'Her satıra bir doğru cevap. İlki "doğru cevap" olarak söylenir.',
                onChanged: (l) => answers = l,
              ),
              TextField(
                controller: explanation,
                minLines: 1,
                maxLines: 3,
                decoration: const InputDecoration(
                    labelText: 'Doğru bilince ek bilgi (isteğe bağlı)', border: OutlineInputBorder()),
              ),
            ]),
          ),
        ),
        actions: [
          if (!isNew) TextButton(onPressed: () => Navigator.pop(ctx, 'delete'), child: const Text('Sil', style: TextStyle(color: Colors.red))),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: const Text('Kaydet')),
        ],
      ),
    );
    if (result == null || !context.mounted) return;
    item
      ..question = question.text.trim()
      ..category = category.text.trim().isEmpty ? 'Bilgi' : category.text.trim()
      ..explanation = explanation.text.trim()
      ..answers = answers;
    if (result == 'save' && (item.question.isEmpty || item.answers.isEmpty)) {
      showSnack(context, 'Soru ve en az bir cevap gerekli', error: true);
      return;
    }
    await context.read<ProfileService>().update((pp) {
      final i = pp.quiz.indexWhere((x) => x.id == original.id);
      if (result == 'delete') {
        if (i >= 0) pp.quiz.removeAt(i);
      } else if (i >= 0) {
        pp.quiz[i] = item;
      } else {
        pp.quiz.add(item);
      }
    });
  }
}
