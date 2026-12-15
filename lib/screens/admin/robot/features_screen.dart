import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/bot_profile.dart';
import '../../../services/profile_service.dart';
import 'common.dart';

/// Uygulamanın yaptığı işleri tek tek açıp kapatma ekranı.
class FeaturesScreen extends StatelessWidget {
  const FeaturesScreen({super.key});

  static const _icons = {
    'scheduleQueries': Icons.calendar_month,
    'qa': Icons.question_answer,
    'autoListen': Icons.hearing,
    'wakeWord': Icons.record_voice_over,
    'fallbackReply': Icons.help_outline,
    'announcements': Icons.campaign,
    'music': Icons.music_note,
    'startupGreeting': Icons.waving_hand,
    'idleChatter': Icons.chat_bubble_outline,
    'sleepSchedule': Icons.bedtime,
    'subtitles': Icons.subtitles,
    'touchToTalk': Icons.touch_app,
    'clock': Icons.access_time,
    'remotePanel': Icons.wifi,
    'smartListening': Icons.graphic_eq,
    'didYouMean': Icons.question_answer,
  };

  @override
  Widget build(BuildContext context) {
    final profiles = context.watch<ProfileService>();
    final p = profiles.profile;
    return AdminPage(
      title: 'Özellikler',
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Text('Robotun yaptığı işleri buradan açıp kapatabilirsiniz. Değişiklik hemen uygulanır.',
              style: TextStyle(color: Colors.black54)),
        ),
        if (p.aiActive)
          Card(
            color: const Color(0xFFFFF3E0),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                  'Yapay zekâ sohbet modu açık (${p.ai.model}). Bu modda dinleme ve ekran dışındaki özellikler çalışmaz; '
                  'robot yalnızca yapay zekâ ile konuşur. Kapatınca buradaki ayarlar geri gelir.'),
            ),
          ),
        Card(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          child: Column(children: [
            for (final f in allFeatures)
              SwitchListTile(
                secondary: Icon(_icons[f.key] ?? Icons.toggle_on, color: kAdminBlue),
                title: Text(f.title),
                subtitle: Text(f.description),
                value: p.featureSetting(f.key),
                onChanged: (v) => profiles.update((pp) => pp.features[f.key] = v),
              ),
          ]),
        ),
      ],
    );
  }
}
