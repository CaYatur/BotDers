import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/model_service.dart';

class ModelSetupScreen extends StatefulWidget {
  final VoidCallback onComplete;

  /// Güncellemeden önce kurulu olan modeller. Verilirse "kurulu seslerle devam et" seçeneği çıkar.
  final String? keepTts;
  final String? keepStt;

  const ModelSetupScreen({super.key, required this.onComplete, this.keepTts, this.keepStt});

  @override
  State<ModelSetupScreen> createState() => _ModelSetupScreenState();
}

class _ModelSetupScreenState extends State<ModelSetupScreen> {
  bool _downloadStarted = false;
  bool _downloadComplete = false;
  String? _error;

  Future<void> _startDownload() async {
    setState(() {
      _downloadStarted = true;
      _error = null;
    });

    final modelService = context.read<ModelService>();
    final success = await modelService.downloadAllModels();

    if (mounted) {
      setState(() {
        _downloadComplete = success;
        if (!success) {
          _error = modelService.statusMessage;
        }
      });
    }
    // Kurulum bitince modeller etkinleşir ve robot kendiliğinden açılır.
    if (success && mounted) {
      await Future.delayed(const Duration(milliseconds: 1200));
      if (mounted) widget.onComplete();
    }
  }

  int _totalMb(ModelService m) {
    var total = 0;
    if (!m.isSttModelReady) total += m.activeSttModel.sizeMb;
    if (!m.isTtsModelReady) total += m.activeTtsModel.sizeMb;
    return total;
  }

  Widget _choiceCard({required String title, required Iterable<Widget> children}) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 520),
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
            child: Text(title,
                style: const TextStyle(color: Colors.amber, fontSize: 15, fontWeight: FontWeight.bold)),
          ),
          ...children,
        ],
      ),
    );
  }

  Widget _choiceTile({
    required String label,
    required String detail,
    required bool recommended,
    required bool installed,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final extra = [if (recommended) 'önerilen', if (installed) 'kurulu'].join(', ');
    return ListTile(
      dense: true,
      onTap: onTap,
      leading: Icon(selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
          color: selected ? Colors.amber : Colors.white54),
      title: Text(extra.isEmpty ? label : '$label ($extra)',
          style: TextStyle(color: Colors.white, fontWeight: selected ? FontWeight.bold : FontWeight.normal)),
      subtitle: Text(detail, style: const TextStyle(color: Colors.white60, fontSize: 12)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final modelService = context.watch<ModelService>();

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF1A237E),
              Color(0xFF283593),
              Color(0xFF3949AB),
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Robot icon
                  const Icon(
                    Icons.smart_toy,
                    size: 80,
                    color: Colors.amber,
                  ),
                  const SizedBox(height: 24),

                  const Text(
                    'Ses Kurulumu',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),

                  if (!_downloadStarted) ...[
                    Text(
                      (widget.keepTts != null
                              ? 'Daha iyi ses modelleri var: çocukları daha iyi anlayan ses tanıma ve daha sevimli bir ses.\n'
                              : 'Robotun konuşabilmesi ve sizi anlayabilmesi için Türkçe ses modelleri kurulacak.\n') +
                          'En iyi modeller seçili geldi; kurulum bitince kendiliğinden etkinleşir.\n'
                          'Toplam boyut: ~${_totalMb(modelService)} MB',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70, fontSize: 16, height: 1.5),
                    ),
                    const SizedBox(height: 20),
                    _choiceCard(
                      title: 'Ses tanıma (dinleme)',
                      children: ModelService.availableSttModels.map((m) => _choiceTile(
                            label: m.name,
                            detail: m.description,
                            recommended: m.id == ModelService.recommendedSttId,
                            installed: modelService.isSttModelDownloaded(m),
                            selected: modelService.activeSttId == m.id,
                            onTap: () => modelService.setActiveStt(m.id),
                          )),
                    ),
                    const SizedBox(height: 12),
                    _choiceCard(
                      title: 'Konuşma sesi',
                      children: ModelService.availableTtsModels.where((m) => !m.isVirtual).map((m) => _choiceTile(
                            label: m.name,
                            detail: m.description,
                            recommended: m.id == ModelService.recommendedTtsId,
                            installed: modelService.isTtsModelDownloaded(m),
                            selected: modelService.activeTtsId == m.id,
                            onTap: () => modelService.setActiveTts(m.id),
                          )),
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton.icon(
                      onPressed: _startDownload,
                      icon: const Icon(Icons.download),
                      label: const Text('Kur ve Başla', style: TextStyle(fontSize: 18)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.amber,
                        foregroundColor: Colors.black87,
                        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                    ),
                  ],

                  if (_downloadStarted && !_downloadComplete && _error == null) ...[
                    const SizedBox(height: 16),
                    Text(
                      modelService.statusMessage,
                      style: const TextStyle(color: Colors.white, fontSize: 16),
                    ),
                    const SizedBox(height: 16),

                    if (modelService.currentProgress != null) ...[
                      Text(
                        '${modelService.currentProgress!.modelName}: ${modelService.currentProgress!.fileName}',
                        style: const TextStyle(color: Colors.white70, fontSize: 14),
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: modelService.currentProgress!.progress > 0
                              ? modelService.currentProgress!.progress
                              : null,
                          minHeight: 12,
                          backgroundColor: Colors.white24,
                          valueColor: const AlwaysStoppedAnimation<Color>(Colors.amber),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        modelService.currentProgress!.progressText,
                        style: const TextStyle(color: Colors.white60, fontSize: 13),
                      ),
                    ] else ...[
                      const CircularProgressIndicator(color: Colors.amber),
                    ],
                  ],

                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.red.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.red.withOpacity(0.5)),
                      ),
                      child: Column(
                        children: [
                          const Icon(Icons.error_outline, color: Colors.red, size: 40),
                          const SizedBox(height: 8),
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.red, fontSize: 14),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: () {
                        setState(() {
                          _downloadStarted = false;
                          _error = null;
                        });
                      },
                      icon: const Icon(Icons.refresh),
                      label: const Text('Tekrar Dene'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.amber,
                        foregroundColor: Colors.black87,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ],

                  if (_downloadComplete) ...[
                    const SizedBox(height: 16),
                    const Icon(Icons.check_circle, color: Colors.green, size: 60),
                    const SizedBox(height: 16),
                    const Text(
                      'Modeller başarıyla indirildi!',
                      style: TextStyle(color: Colors.green, fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton.icon(
                      onPressed: widget.onComplete,
                      icon: const Icon(Icons.arrow_forward),
                      label: const Text('Başla', style: TextStyle(fontSize: 18)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                    ),
                  ],

                  const SizedBox(height: 32),

                  // Kurulu modellerle devam
                  if (!_downloadStarted && widget.keepTts != null && widget.keepStt != null)
                    TextButton(
                      onPressed: () {
                        modelService.setActiveTts(widget.keepTts!);
                        modelService.setActiveStt(widget.keepStt!);
                        widget.onComplete();
                      },
                      child: const Text(
                        'Şimdilik kurulu seslerle devam et',
                        style: TextStyle(color: Colors.white70, fontSize: 15),
                      ),
                    ),

                  // Skip button
                  if (!_downloadComplete && widget.keepTts == null)
                    TextButton(
                      onPressed: widget.onComplete,
                      child: const Text(
                        'Modelsiz Devam Et (sadece yazılı mod)',
                        style: TextStyle(color: Colors.white38, fontSize: 13),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
