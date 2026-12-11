import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../models/face_config.dart';

const kAdminBlue = Color(0xFF283593);

/// Yönetim ekranlarında ortak sayfa iskeleti.
class AdminPage extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final List<Widget>? actions;
  final Widget? floating;
  const AdminPage({super.key, required this.title, required this.children, this.actions, this.floating});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: Text(title),
        backgroundColor: kAdminBlue,
        foregroundColor: Colors.white,
        actions: actions,
      ),
      floatingActionButton: floating,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 90), children: children),
        ),
      ),
    );
  }
}

class SectionCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> children;
  final IconData? icon;
  const SectionCard({super.key, required this.title, this.subtitle, required this.children, this.icon});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              if (icon != null) ...[Icon(icon, color: kAdminBlue), const SizedBox(width: 8)],
              Expanded(
                child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFF1A237E))),
              ),
            ]),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(subtitle!, style: const TextStyle(color: Colors.black54, fontSize: 13)),
            ],
            const SizedBox(height: 10),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// Etiketli kaydırıcı.
class LabeledSlider extends StatelessWidget {
  final String label;
  final double value, min, max;
  final int? divisions;
  final String Function(double)? format;
  final ValueChanged<double> onChanged;
  const LabeledSlider({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.divisions,
    this.format,
  });

  @override
  Widget build(BuildContext context) {
    final v = value.clamp(min, max).toDouble();
    return Row(children: [
      SizedBox(width: 150, child: Text(label, style: const TextStyle(fontSize: 14))),
      Expanded(child: Slider(value: v, min: min, max: max, divisions: divisions, onChanged: onChanged)),
      SizedBox(
        width: 56,
        child: Text(format?.call(v) ?? v.toStringAsFixed(2), textAlign: TextAlign.right, style: const TextStyle(fontSize: 13)),
      ),
    ]);
  }
}

/// Renk seçici satırı: hazır renkler + hex kodu.
class ColorRow extends StatelessWidget {
  final String label;
  final Color color;
  final ValueChanged<Color> onChanged;
  final bool allowAlpha;
  const ColorRow({super.key, required this.label, required this.color, required this.onChanged, this.allowAlpha = false});

  static const swatches = [
    Color(0xFF5CE1FF), Color(0xFF00B0FF), Color(0xFF2962FF), Color(0xFF071440), Color(0xFF0E2A78),
    Color(0xFF1B5E20), Color(0xFF39FF6A), Color(0xFFFFEB3B), Color(0xFFFFB74D), Color(0xFFFF7043),
    Color(0xFFFF5C8A), Color(0xFFE040FB), Color(0xFF7C4DFF), Color(0xFFFFFFFF), Color(0xFFB0BEC5),
    Color(0xFF263238), Color(0xFF111111), Color(0xFF000000), Color(0xFFFCE4EC), Color(0xFF3E1F47),
  ];

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      trailing: GestureDetector(
        onTap: () async {
          final c = await pickColor(context, color, allowAlpha: allowAlpha);
          if (c != null) onChanged(c);
        },
        child: Container(
          width: 64,
          height: 34,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.black26),
          ),
        ),
      ),
    );
  }
}

Future<Color?> pickColor(BuildContext context, Color initial, {bool allowAlpha = false}) {
  final ctrl = TextEditingController(text: colorToHex(initial).replaceFirst('#', ''));
  Color current = initial;
  return showDialog<Color>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        title: const Text('Renk seç'),
        content: SizedBox(
          width: 340,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final c in ColorRow.swatches)
                GestureDetector(
                  onTap: () => setS(() {
                    current = allowAlpha ? c.withValues(alpha: current.a) : c;
                    ctrl.text = colorToHex(current).replaceFirst('#', '');
                  }),
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: c,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.black26),
                    ),
                  ),
                ),
            ]),
            const SizedBox(height: 14),
            TextField(
              controller: ctrl,
              decoration: InputDecoration(
                labelText: allowAlpha ? 'Renk kodu (AARRGGBB veya RRGGBB)' : 'Renk kodu (RRGGBB)',
                prefixText: '#',
              ),
              onChanged: (v) {
                final c = colorFromHex('#$v', current);
                setS(() => current = c);
              },
            ),
            if (allowAlpha)
              Row(children: [
                const Text('Saydamlık'),
                Expanded(
                  child: Slider(
                    value: current.a,
                    onChanged: (v) => setS(() {
                      current = current.withValues(alpha: v);
                      ctrl.text = colorToHex(current).replaceFirst('#', '');
                    }),
                  ),
                ),
              ]),
            const SizedBox(height: 10),
            Container(height: 36, decoration: BoxDecoration(color: current, borderRadius: BorderRadius.circular(8))),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(ctx, current), child: const Text('Seç')),
        ],
      ),
    ),
  );
}

/// Birden çok satırlık metin listesi düzenleyici (her satır bir seçenek).
class LinesField extends StatefulWidget {
  final String label;
  final String? hint;
  final List<String> lines;
  final ValueChanged<List<String>> onChanged;
  final int minLines;
  const LinesField({super.key, required this.label, required this.lines, required this.onChanged, this.hint, this.minLines = 3});

  @override
  State<LinesField> createState() => _LinesFieldState();
}

class _LinesFieldState extends State<LinesField> {
  late final TextEditingController _c = TextEditingController(text: widget.lines.join('\n'));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: _c,
        minLines: widget.minLines,
        maxLines: 12,
        decoration: InputDecoration(
          labelText: widget.label,
          helperText: widget.hint ?? 'Her satıra bir tane yazın. Rastgele biri seçilir.',
          border: const OutlineInputBorder(),
          alignLabelWithHint: true,
        ),
        onChanged: (v) => widget.onChanged(
          v.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
        ),
      ),
    );
  }
}

/// Haftanın günlerini seçme çipleri.
class DaysPicker extends StatelessWidget {
  final List<int> days;
  final ValueChanged<List<int>> onChanged;
  const DaysPicker({super.key, required this.days, required this.onChanged});

  static const names = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];

  @override
  Widget build(BuildContext context) {
    return Wrap(spacing: 6, runSpacing: 4, children: [
      for (int d = 1; d <= 7; d++)
        FilterChip(
          label: Text(names[d - 1]),
          selected: days.contains(d),
          onSelected: (on) {
            final next = [...days];
            if (on) {
              next.add(d);
            } else {
              next.remove(d);
            }
            next.sort();
            onChanged(next.toSet().toList());
          },
        ),
      ActionChip(label: const Text('Hafta içi'), onPressed: () => onChanged([1, 2, 3, 4, 5])),
      ActionChip(label: const Text('Her gün'), onPressed: () => onChanged([1, 2, 3, 4, 5, 6, 7])),
    ]);
  }
}

Future<String?> pickTime(BuildContext context, String current) async {
  final parts = current.split(':');
  final initial = TimeOfDay(
    hour: int.tryParse(parts.isNotEmpty ? parts[0] : '') ?? 9,
    minute: int.tryParse(parts.length > 1 ? parts[1] : '') ?? 0,
  );
  final t = await showTimePicker(
    context: context,
    initialTime: initial,
    builder: (ctx, child) => MediaQuery(data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true), child: child!),
  );
  if (t == null) return null;
  return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

void showSnack(BuildContext context, String text, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(text),
    backgroundColor: error ? Colors.red.shade700 : null,
  ));
}

Future<bool> confirmDialog(BuildContext context, String title, String message, {String ok = 'Evet'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ok)),
      ],
    ),
  );
  return r == true;
}

/// Dosya seçer ve içeriğini döndürür (adıyla birlikte).
Future<({Uint8List bytes, String name})?> pickFileBytes({List<String>? extensions, FileType type = FileType.any}) async {
  final r = await FilePicker.platform.pickFiles(
    type: extensions != null ? FileType.custom : type,
    allowedExtensions: extensions,
    withData: true,
  );
  if (r == null || r.files.isEmpty) return null;
  final f = r.files.first;
  Uint8List? bytes = f.bytes;
  if (bytes == null && f.path != null) bytes = await File(f.path!).readAsBytes();
  if (bytes == null) return null;
  return (bytes: bytes, name: f.name);
}

/// Dosyayı kullanıcının seçtiği yere kaydeder. Kaydedilen yolu ya da null döner.
Future<String?> saveFileBytes(String fileName, Uint8List bytes, {List<String>? extensions}) async {
  final mobile = Platform.isAndroid || Platform.isIOS;
  final path = await FilePicker.platform.saveFile(
    dialogTitle: 'Kaydet',
    fileName: fileName,
    type: extensions != null ? FileType.custom : FileType.any,
    allowedExtensions: extensions,
    bytes: mobile ? bytes : null,
  );
  if (path == null) return null;
  if (!mobile) await File(path).writeAsBytes(bytes);
  return path;
}
