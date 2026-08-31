import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/model_service.dart';

class ModelSetupScreen extends StatefulWidget {
  final VoidCallback onComplete;

  const ModelSetupScreen({super.key, required this.onComplete});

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
                    'BotDers Kurulumu',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),

                  if (!_downloadStarted) ...[
                    const Text(
                      'Türkçe ses tanıma ve konuşma modelleri indirilecek.\n'
                      'Bu işlem internet bağlantınıza bağlı olarak biraz zaman alabilir.\n\n'
                      'Toplam boyut: ~250 MB',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 16,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 32),
                    ElevatedButton.icon(
                      onPressed: _startDownload,
                      icon: const Icon(Icons.download),
                      label: const Text('Modelleri İndir', style: TextStyle(fontSize: 18)),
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

                  // Skip button
                  if (!_downloadComplete)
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
