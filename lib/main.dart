import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';
import 'models/bot_profile.dart';
import 'services/storage_service.dart';
import 'services/voice_service.dart';
import 'services/schedule_service.dart';
import 'services/chat_service.dart';
import 'services/model_service.dart';
import 'services/profile_service.dart';
import 'services/music_service.dart';
import 'services/robot_state.dart';
import 'services/scheduler_service.dart';
import 'services/kiosk_service.dart';
import 'services/remote_panel_service.dart';
import 'services/stats_service.dart';
import 'services/ambient_service.dart';
import 'services/presence_service.dart';
import 'services/schedule_link.dart';
import 'services/stt_tuner.dart';
import 'screens/home_screen.dart';
import 'screens/model_setup_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  BotProfile.aiSupported = Platform.isWindows || Platform.isLinux || Platform.isMacOS;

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

  // Botun kişiliği (ad, yüz, özellikler, duyurular, şarkılar, soru-cevaplar)
  final profileService = ProfileService(storageService);
  await profileService.init();

  final kioskService = KioskService();
  await kioskService.apply(profileService.profile.kiosk);

  final modelService = ModelService();
  await modelService.init();
  modelService.onSelectionChanged = (tts, stt) => storageService.saveModelSelection(tts, stt);

  // Önceki açılışta ses tanıma modeli açılırken uygulama kapandıysa (çoğunlukla bellek yetmedi)
  // o modeli bu cihazda bir daha kendiliğinden seçme; bir alt modele geç.
  final crashedStt = await VoiceService.takeSttCrashMarker();
  if (crashedStt != null && SttTuner.lighterThan(crashedStt) != null) {
    await storageService.setSttAvoid({...storageService.sttAvoid, crashedStt});
    if (storageService.savedSttModel == crashedStt) {
      await storageService.saveModelSelection(storageService.savedTtsModel ?? ModelService.recommendedTtsId,
          SttTuner.lighterThan(crashedStt)!);
    }
    debugPrint('$crashedStt açılırken uygulama kapanmış; bu cihazda daha hafif modele geçiliyor');
  }
  modelService.avoidStt = storageService.sttAvoid;
  modelService.restoreSelection(
      ttsId: storageService.savedTtsModel, sttId: storageService.savedSttModel);

  // Önerilen modeller değiştiyse (ör. çocuklar için yeni ses, daha iyi ses tanıma) bir kez
  // kurulum ekranında sun; istenirse kurulu modellerle devam edilebilir.
  String? keepTts, keepStt;
  if (storageService.modelDefaultsVersion < ModelService.defaultsVersion) {
    if (modelService.areModelsReady) {
      final prevTts = modelService.activeTtsId;
      final prevStt = modelService.activeSttId;
      final wantStt = ModelService.recommendedSttId;
      final pref = ModelService.sttPreference;
      if (prevTts != ModelService.recommendedTtsId) modelService.setActiveTts(ModelService.recommendedTtsId);
      if (pref.indexOf(prevStt) > pref.indexOf(wantStt)) modelService.setActiveStt(wantStt);
      if (!modelService.areModelsReady) {
        keepTts = prevTts;
        keepStt = prevStt;
      }
    }
    await storageService.setModelDefaultsVersion(ModelService.defaultsVersion);
  }

  VoiceService.sttThreadsOverride = storageService.sttThreads;
  final voiceService = VoiceService(modelService);
  voiceService.ttsSpeed = storageService.ttsSpeed;
  voiceService.micSource = storageService.micSource;
  voiceService.micAutoGain = storageService.micAutoGain;
  voiceService.micConfigIndex = storageService.micCfgIndex;
  voiceService.onMicConfigChanged = (i) {
    if (i != storageService.micCfgIndex) storageService.setMicCfgIndex(i);
  };
  voiceService.sttEngineSetting = storageService.sttEngine;
  voiceService.sysPreferOffline = storageService.sysSttPreferOffline;
  voiceService.sysMuteBeep = storageService.sysSttMuteBeep;
  voiceService.whisperSlow = storageService.sttWhisperSlow;
  _applyVoiceSettings(voiceService, profileService);
  // Ses modelleri arka planda açılır: büyük model yüklenirken ekran beyaz kalıp donmasın.
  await voiceService.init(waitForModels: false);

  // Ses tanıma modelini tabletin hızına göre seç (ilk kez açılan modelde kısa bir hız testi).
  final sttTuner = SttTuner(storageService, modelService, voiceService);
  voiceService.modelsReady
      .then((_) => Future.delayed(const Duration(seconds: 20), sttTuner.maybeAutoTune));

  final robotState = RobotState();
  final musicService = MusicService(profileService, voiceService);
  final scheduleService = ScheduleService(storageService);
  final chatService = ChatService(
      storageService, scheduleService, voiceService, profileService, musicService, robotState);
  chatService.init();

  final statsService = StatsService(storageService, profileService);
  await statsService.init();
  chatService.stats = statsService;

  final schedulerService = SchedulerService(profileService, voiceService, musicService, robotState);
  schedulerService.speakHook = (text, emotion) => chatService.say(text, emotion: emotion);
  schedulerService.onWake = () => chatService.greet();
  schedulerService.onTimerEnd = () => chatService.timerFinished();
  schedulerService.factProvider = chatService.pickFact;
  schedulerService.generatedAnnouncements = () => profileService.profile.feature('scheduleAnnouncements')
      ? buildScheduleAnnouncements(profileService.profile, storageService.allSchedules)
      : const [];
  schedulerService.start();

  // Gelen-gideni selamlama (kamera / sensör)
  final presenceService = PresenceService(profileService, robotState, voiceService, musicService);
  presenceService.stats = statsService;
  presenceService.greetHook = (text, emotion) => chatService.say(text, emotion: emotion);

  final remotePanel = RemotePanelService(storageService, profileService, chatService, musicService,
      robotState, schedulerService, voiceService);
  remotePanel.stats = statsService;
  remotePanel.presence = presenceService;

  final ambientService = AmbientService(profileService, robotState, voiceService, musicService);
  ambientService.stats = statsService;
  ambientService.speakHook = (text, emotion) => chatService.say(text, emotion: emotion);
  ambientService.start();
  await remotePanel.loadSensorKey();

  // Profil değişince ses ayarlarını, kiosk ayarlarını ve uzaktan paneli güncelle
  profileService.addListener(() {
    _applyVoiceSettings(voiceService, profileService);
    musicService.applyVolume();
    kioskService.apply(profileService.profile.kiosk);
    remotePanel.sync();
    presenceService.sync();
  });
  storageService.addListener(remotePanel.sync);
  await remotePanel.sync();

  // Uykuda ekranı karart
  bool lastSleeping = false;
  robotState.addListener(() {
    final sleeping = robotState.isSleeping;
    if (sleeping == lastSleeping) return;
    lastSleeping = sleeping;
    final dim = profileService.profile.kiosk.dimWhenSleeping;
    kioskService.setBrightness(sleeping && dim ? 0.03 : -1);
    presenceService.sync(); // uykuda kamera kapanır
  });
  await presenceService.sync();

  if (profileService.profile.kiosk.lockOnStart) {
    kioskService.lockToApp();
  }

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<StorageService>.value(value: storageService),
        ChangeNotifierProvider<ModelService>.value(value: modelService),
        ChangeNotifierProvider<VoiceService>.value(value: voiceService),
        Provider<ScheduleService>.value(value: scheduleService),
        ChangeNotifierProvider<ChatService>.value(value: chatService),
        ChangeNotifierProvider<ProfileService>.value(value: profileService),
        ChangeNotifierProvider<RobotState>.value(value: robotState),
        ChangeNotifierProvider<MusicService>.value(value: musicService),
        ChangeNotifierProvider<SchedulerService>.value(value: schedulerService),
        ChangeNotifierProvider<KioskService>.value(value: kioskService),
        ChangeNotifierProvider<RemotePanelService>.value(value: remotePanel),
        ChangeNotifierProvider<StatsService>.value(value: statsService),
        ChangeNotifierProvider<PresenceService>.value(value: presenceService),
        ChangeNotifierProvider<AmbientService>.value(value: ambientService),
        ChangeNotifierProvider<SttTuner>.value(value: sttTuner),
      ],
      child: BotDersApp(modelsReady: modelService.areModelsReady, keepTts: keepTts, keepStt: keepStt),
    ),
  );
}

void _applyVoiceSettings(VoiceService voice, ProfileService profiles) {
  final p = profiles.profile;
  voice.speechThresholdDb = p.conversation.micThresholdDb;
  voice.speechVolume = p.conversation.speechVolume;
  voice.adaptiveThreshold = p.conversation.micAdaptive;
  voice.silenceMs = p.conversation.silenceMs;
  voice.maxListenSec = p.conversation.maxListenSec;
  voice.noiseSuppress = p.conversation.noiseSuppress;
  voice.voicePitch = p.conversation.voicePitch;
  voice.useVad = p.feature('smartListening');
  voice.earlyListen = p.feature('listenWhileSpeaking');
  voice.maxUtteranceSec = p.conversation.maxUtteranceSec;
  final wantAuto = p.feature('autoListen');
  if (voice.autoListen != wantAuto) voice.autoListen = wantAuto;
}

class BotDersApp extends StatelessWidget {
  final bool modelsReady;
  final String? keepTts;
  final String? keepStt;
  const BotDersApp({super.key, required this.modelsReady, this.keepTts, this.keepStt});

  @override
  Widget build(BuildContext context) {
    final botName = context.watch<ProfileService>().botName;
    return MaterialApp(
      title: botName,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1A237E),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      home: modelsReady ? const HomeScreen() : _SetupWrapper(keepTts: keepTts, keepStt: keepStt),
    );
  }
}

class _SetupWrapper extends StatefulWidget {
  final String? keepTts;
  final String? keepStt;
  const _SetupWrapper({this.keepTts, this.keepStt});

  @override
  State<_SetupWrapper> createState() => _SetupWrapperState();
}

class _SetupWrapperState extends State<_SetupWrapper> {
  bool _leaving = false;

  @override
  Widget build(BuildContext context) {
    if (_leaving) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Ses modelleri açılıyor, bu biraz sürebilir…', style: TextStyle(fontSize: 18)),
            ],
          ),
        ),
      );
    }
    return ModelSetupScreen(
      keepTts: widget.keepTts,
      keepStt: widget.keepStt,
      onComplete: () async {
        if (_leaving) return;
        setState(() => _leaving = true);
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
