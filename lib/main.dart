import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';
import 'services/storage_service.dart';
import 'services/voice_service.dart';
import 'services/schedule_service.dart';
import 'services/chat_service.dart';
import 'services/model_service.dart';
import 'screens/home_screen.dart';
import 'screens/model_setup_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize window manager for Windows
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    await windowManager.ensureInitialized();
  }

  final storageService = StorageService();
  await storageService.init();

  // Apply fullscreen if saved
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    if (storageService.isFullscreen) {
      await windowManager.setFullScreen(true);
    }
  }

  final modelService = ModelService();
  await modelService.init();

  final voiceService = VoiceService(modelService);
  await voiceService.init();

  final scheduleService = ScheduleService(storageService);
  final chatService = ChatService(storageService, scheduleService, voiceService);
  chatService.init();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<StorageService>.value(value: storageService),
        ChangeNotifierProvider<ModelService>.value(value: modelService),
        ChangeNotifierProvider<VoiceService>.value(value: voiceService),
        Provider<ScheduleService>.value(value: scheduleService),
        ChangeNotifierProvider<ChatService>.value(value: chatService),
      ],
      child: BotDersApp(modelsReady: modelService.areModelsReady),
    ),
  );
}

class BotDersApp extends StatelessWidget {
  final bool modelsReady;
  const BotDersApp({super.key, required this.modelsReady});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BotDers',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1A237E),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      home: modelsReady ? const HomeScreen() : const _SetupWrapper(),
    );
  }
}

class _SetupWrapper extends StatefulWidget {
  const _SetupWrapper();

  @override
  State<_SetupWrapper> createState() => _SetupWrapperState();
}

class _SetupWrapperState extends State<_SetupWrapper> {
  @override
  Widget build(BuildContext context) {
    return ModelSetupScreen(
      onComplete: () async {
        final voiceService = context.read<VoiceService>();
        final navigator = Navigator.of(context);
        await voiceService.reinitialize();

        if (mounted) {
          navigator.pushReplacement(
            MaterialPageRoute(builder: (_) => const HomeScreen()),
          );
        }
      },
    );
  }
}
