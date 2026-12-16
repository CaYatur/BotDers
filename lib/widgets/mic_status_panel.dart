import 'dart:async';

import 'package:flutter/material.dart';

import '../services/voice_service.dart';

/// Mikrofonun o anki durumu: hangi motor, hangi ayar, ses geliyor mu, son hata.
/// Robot hiç duymuyorsa sorunun mikrofonda mı, ses tanımada mı olduğunu gösterir.
class MicStatusPanel extends StatefulWidget {
  final VoiceService voice;
  const MicStatusPanel({super.key, required this.voice});

  @override
  State<MicStatusPanel> createState() => _MicStatusPanelState();
}

class _MicStatusPanelState extends State<MicStatusPanel> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(milliseconds: 400), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.voice;
    final d = v.micDiag;
    final level = v.micLevel.clamp(0.0, 1.0);
    final bad = d.permissionDenied || d.captureFailed;
    const small = TextStyle(fontSize: 12);
    final rows = <(String, String)>[
      ('Ses tanıma', '${d.engine.isEmpty ? '-' : d.engine} (${v.engineChoice.reason})'),
      ('Mikrofon ayarı', d.config.isEmpty ? '-' : d.config),
      ('Durum', d.state),
      if (d.rate > 0) ('Gelen ses', '${d.chunks} parça, ${d.nonZero > 0 ? 'ses var' : 'ses yok'}'),
      if (d.lastError.isNotEmpty) ('Son hata', d.lastError),
    ];
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bad ? Colors.red.withValues(alpha: 0.08) : Colors.grey.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(bad ? Icons.mic_off : Icons.mic, size: 18, color: bad ? Colors.red : Colors.green),
              const SizedBox(width: 6),
              const Text('Mikrofon seviyesi', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(width: 10),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: level,
                    minHeight: 10,
                    color: level > 0.15 ? Colors.green : Colors.grey,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text.rich(TextSpan(children: [
                TextSpan(text: '${r.$1}: ', style: small.copyWith(fontWeight: FontWeight.w600)),
                TextSpan(text: r.$2, style: small),
              ])),
            ),
          if (d.permissionDenied)
            const Text('Mikrofon izni yok: tablet ayarlarından uygulamaya mikrofon izni verin.',
                style: TextStyle(fontSize: 12, color: Colors.red)),
          const SizedBox(height: 4),
          const Text('Konuşunca çubuk hareket etmiyorsa robot sesi hiç almıyordur.',
              style: TextStyle(fontSize: 11, color: Colors.grey)),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Mikrofonu yeniden dene'),
              onPressed: () => v.retryMic(),
            ),
          ),
        ],
      ),
    );
  }
}
