import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/bot_profile.dart';
import '../../../services/profile_service.dart';
import '../../../services/stats_service.dart';
import 'common.dart';
import 'qa_screen.dart';

/// Kullanım istatistikleri ve robotun anlamadığı cümleler.
class StatsScreen extends StatelessWidget {
  const StatsScreen({super.key});

  static const _labels = {
    'heard': 'Duyduğu cümle',
    'answered': 'Verdiği cevap',
    'unknown': 'Anlamadığı',
    'quiz': 'Oynanan oyun',
    'quizCorrect': 'Bilinen soru',
    'song': 'Çalınan şarkı',
    'timer': 'Kurulan sayaç',
    'touch': 'Dokunma',
    'arrive': 'Hoş geldin',
    'depart': 'Güle güle',
    'visitor': 'Merhaba (gelen-giden)',
  };

  Widget _counts(Map<String, int> m) {
    final keys = _labels.keys.where((k) => (m[k] ?? 0) > 0).toList();
    if (keys.isEmpty) return const Text('Henüz kayıt yok.');
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final k in keys) Chip(label: Text('${_labels[k]}: ${m[k]}')),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final stats = context.watch<StatsService>();
    final profiles = context.watch<ProfileService>();
    final p = profiles.profile;
    final qaById = {for (final q in p.qa) q.id: q};
    final unknown = stats.unknownSorted();
    final top = stats.topQa(10);

    return AdminPage(
      title: 'İstatistik ve Öğrenme',
      children: [
        SectionCard(title: 'Bugün', icon: Icons.today, children: [_counts(stats.day(DateTime.now()))]),
        SectionCard(title: 'Son 7 gün', icon: Icons.date_range, children: [_counts(stats.lastDays(7))]),
        SectionCard(
          title: 'En çok sorulanlar',
          icon: Icons.trending_up,
          children: [
            for (final e in top)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(qaById[e.key]?.questions.firstOrNull ?? '(silinmiş soru)'),
                trailing: Text('${e.value}'),
              ),
            if (top.isEmpty) const Text('Henüz kayıt yok.'),
          ],
        ),
        SectionCard(
          title: 'Anlamadığı cümleler (${unknown.length})',
          subtitle: p.feature('questionLog')
              ? 'Robotun cevap veremediği cümleler. Dokunup cevap yazarsanız soru-cevaba eklenir ve listeden çıkar.'
              : '"Anlaşılmayan soruları kaydet" özelliği kapalı; yeni cümle eklenmiyor.',
          icon: Icons.school,
          children: [
            for (final u in unknown)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(u.text),
                subtitle: Text('${u.count} kez · son: ${u.last.day}.${u.last.month} ${u.last.hour.toString().padLeft(2, '0')}:${u.last.minute.toString().padLeft(2, '0')}'),
                trailing: IconButton(
                  tooltip: 'Listeden sil',
                  icon: const Icon(Icons.close),
                  onPressed: () => stats.dismissUnknown(u.text),
                ),
                onTap: () async {
                  final saved = await editQaItem(
                    context,
                    QaItem(category: 'Öğrenilen', questions: [u.text]),
                    isNew: true,
                  );
                  if (saved) stats.dismissUnknown(u.text);
                },
              ),
            if (unknown.isEmpty) const Text('Liste boş.'),
            if (unknown.isNotEmpty)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () async {
                    if (await confirmDialog(context, 'Listeyi temizle', 'Anlaşılmayan cümlelerin hepsi silinsin mi?')) {
                      stats.clearUnknown();
                    }
                  },
                  icon: const Icon(Icons.delete_sweep),
                  label: const Text('Listeyi temizle'),
                ),
              ),
          ],
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () async {
              if (await confirmDialog(context, 'Bütün istatistikleri sıfırla', 'Sayılar ve liste silinsin mi?')) {
                stats.clearAll();
              }
            },
            child: const Text('Bütün istatistikleri sıfırla', style: TextStyle(color: Colors.red)),
          ),
        ),
      ],
    );
  }
}
