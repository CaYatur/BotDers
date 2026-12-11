import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/face_config.dart';
import '../services/voice_service.dart';
import '../services/chat_service.dart';
import '../services/music_service.dart';
import '../services/profile_service.dart';
import '../services/robot_state.dart';
import '../services/scheduler_service.dart';
import '../services/storage_service.dart';
import '../widgets/mascot_widget.dart';
import '../widgets/robot_face.dart';
import 'admin/admin_login_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin {
  final TextEditingController _textController = TextEditingController();
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;
  bool _showTextInput = false;
  Timer? _clockTimer;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.3).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chat = context.read<ChatService>();
      chat.greet();
    });
    // Saat göstergesi için dakikada bir yenile
    _clockTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted && context.read<ProfileService>().feature('clock')) setState(() {});
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _pulseController.dispose();
    _textController.dispose();
    super.dispose();
  }

  List<Color> _getThemeColors() {
    final storage = context.read<StorageService>();
    switch (storage.themeMode) {
      case 'black':
        return [const Color(0xFF000000), const Color(0xFF111111), const Color(0xFF1A1A1A)];
      case 'dark_blue':
        return [const Color(0xFF0D1B2A), const Color(0xFF1B2838), const Color(0xFF253545)];
      case 'dark_green':
        return [const Color(0xFF0B1A0B), const Color(0xFF1B3A1B), const Color(0xFF2E5E2E)];
      case 'dark_red':
        return [const Color(0xFF1A0B0B), const Color(0xFF3A1B1B), const Color(0xFF5E2E2E)];
      case 'dark_purple':
        return [const Color(0xFF1A0B2E), const Color(0xFF2D1B4E), const Color(0xFF3F2B6E)];
      case 'custom':
        return [
          Color(storage.customBgColor1),
          Color(storage.customBgColor2),
          Color(storage.customBgColor3),
        ];
      default: // 'default'
        return [const Color(0xFF1A237E), const Color(0xFF283593), const Color(0xFF3949AB)];
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<ProfileService>().profile;
    if (profile.displayMode == 'face') return _buildFaceMode(context);
    return _buildLegacy(context);
  }

  // ================= Robot yüzü modu (varsayılan) =================

  void _openAdmin() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminLoginScreen()));
  }

  Emotion _faceEmotion(VoiceService voice, RobotState robot, MusicService music) {
    if (robot.isSleeping) return Emotion.sleeping;
    if (music.isPlaying) return Emotion.music;
    final transient = robot.transientEmotion;
    if (voice.state == VoiceState.listening) {
      return transient == Emotion.neutral ? Emotion.listening : transient;
    }
    if (voice.state == VoiceState.thinking) return Emotion.thinking;
    if (transient != Emotion.neutral) return transient;
    if (voice.state == VoiceState.speaking) return Emotion.happy;
    return Emotion.neutral;
  }

  Future<void> _onFaceTap() async {
    final profiles = context.read<ProfileService>();
    final robot = context.read<RobotState>();
    final music = context.read<MusicService>();
    final voice = context.read<VoiceService>();
    final chat = context.read<ChatService>();

    if (robot.isSleeping) {
      robot.wakeFor(const Duration(minutes: 3));
      voice.resumeListening();
      await chat.greet();
      return;
    }
    if (music.isActive) {
      await music.stop();
      return;
    }
    if (voice.state == VoiceState.speaking) {
      await voice.stopSpeaking();
      return;
    }
    if (!profiles.feature('touchToTalk')) {
      robot.setEmotion(Emotion.happy, hold: const Duration(milliseconds: 1500));
      return;
    }
    robot.openSession(profiles.profile.conversation.sessionSeconds);
    robot.setEmotion(Emotion.listening, hold: const Duration(seconds: 2));
    await chat.startListening();
  }

  Widget _hiddenCorner({required Alignment alignment, required int holdSeconds, required VoidCallback onHold}) {
    return Align(
      alignment: alignment,
      child: RawGestureDetector(
        behavior: HitTestBehavior.translucent,
        gestures: {
          LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
            () => LongPressGestureRecognizer(duration: Duration(seconds: holdSeconds)),
            (r) => r.onLongPress = onHold,
          ),
        },
        child: const SizedBox(width: 110, height: 110),
      ),
    );
  }

  Widget _buildFaceMode(BuildContext context) {
    final voice = context.watch<VoiceService>();
    final chat = context.watch<ChatService>();
    final robot = context.watch<RobotState>();
    final music = context.watch<MusicService>();
    final scheduler = context.watch<SchedulerService>();
    final profiles = context.watch<ProfileService>();
    final p = profiles.profile;
    final emotion = _faceEmotion(voice, robot, music);

    String subtitle = '';
    if (p.feature('subtitles')) {
      if (robot.announcing && scheduler.speakingText.isNotEmpty) {
        subtitle = scheduler.speakingText;
      } else if (music.isActive && music.current != null) {
        subtitle = '♪ ${music.current!.name} ♪';
      } else if (voice.state == VoiceState.speaking) {
        subtitle = chat.lastBotMessage;
      }
    }
    final now = DateTime.now();
    final clock = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final hold = p.kiosk.adminHoldSeconds.clamp(1, 15);

    return Scaffold(
      backgroundColor: p.face.bgBottom,
      body: Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _onFaceTap,
            child: RobotFace(
              config: p.face,
              emotion: emotion,
              listening: voice.state == VoiceState.listening,
              mouthLevel: () => voice.mouthLevel,
              micLevel: () => voice.micLevel,
            ),
          ),

          if (subtitle.isNotEmpty)
            Positioned(
              left: 24,
              right: 24,
              bottom: 18,
              child: IgnorePointer(
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Text(
                      subtitle,
                      textAlign: TextAlign.center,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: p.subtitleSize.toDouble(),
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                      ),
                    ),
                  ),
                ),
              ),
            ),

          if (p.feature('clock'))
            Positioned(
              top: 14,
              right: 22,
              child: IgnorePointer(
                child: Text(
                  clock,
                  style: TextStyle(
                    color: p.face.eyeColor.withValues(alpha: 0.75),
                    fontSize: 30,
                    fontWeight: FontWeight.w300,
                  ),
                ),
              ),
            ),

          if (robot.banner.isNotEmpty)
            Positioned(
              top: 14,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(robot.banner, style: const TextStyle(color: Colors.white70, fontSize: 15)),
                  ),
                ),
              ),
            ),

          // Gizli köşeler: sol üst basılı tut = yönetim, sağ üst basılı tut = klavye
          _hiddenCorner(alignment: Alignment.topLeft, holdSeconds: hold, onHold: _openAdmin),
          _hiddenCorner(
            alignment: Alignment.topRight,
            holdSeconds: hold,
            onHold: () => setState(() => _showTextInput = !_showTextInput),
          ),

          if (p.kiosk.showTopBar)
            Positioned(
              top: 6,
              right: 6,
              child: SafeArea(
                child: Row(
                  children: [
                    IconButton(
                      icon: Icon(voice.autoListen ? Icons.hearing : Icons.hearing_disabled,
                          color: voice.autoListen ? Colors.greenAccent : Colors.white38),
                      onPressed: () => voice.autoListen = !voice.autoListen,
                    ),
                    IconButton(
                      icon: Icon(_showTextInput ? Icons.keyboard_hide : Icons.keyboard, color: Colors.white70),
                      onPressed: () => setState(() => _showTextInput = !_showTextInput),
                    ),
                    IconButton(icon: const Icon(Icons.settings, color: Colors.white70), onPressed: _openAdmin),
                  ],
                ),
              ),
            ),

          if (_showTextInput)
            Positioned(left: 0, right: 0, bottom: 0, child: _buildTextInput()),
        ],
      ),
    );
  }

  Widget _buildTextInput() {
    return Container(
      padding: const EdgeInsets.all(12),
      color: Colors.black54,
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _textController,
                autofocus: true,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'Mesajını yaz...',
                  hintStyle: const TextStyle(color: Colors.white54),
                  filled: true,
                  fillColor: Colors.white12,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(25), borderSide: BorderSide.none),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                ),
                onSubmitted: _sendText,
              ),
            ),
            const SizedBox(width: 8),
            CircleAvatar(
              backgroundColor: const Color(0xFF4CAF50),
              child: IconButton(
                icon: const Icon(Icons.send, color: Colors.white),
                onPressed: () => _sendText(_textController.text),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close, color: Colors.white70),
              onPressed: () => setState(() => _showTextInput = false),
            ),
          ],
        ),
      ),
    );
  }

  // ================= Eski maskot modu =================

  Widget _buildLegacy(BuildContext context) {
    final voice = context.watch<VoiceService>();
    final chat = context.watch<ChatService>();
    context.watch<StorageService>();
    final isLandscape = MediaQuery.of(context).orientation == Orientation.landscape;
    final themeColors = _getThemeColors();

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: themeColors,
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // Top bar
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '🤖 ${context.watch<ProfileService>().botName}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Row(
                      children: [
                        // Auto-listen toggle
                        IconButton(
                          icon: Icon(
                            voice.autoListen ? Icons.hearing : Icons.hearing_disabled,
                            color: voice.autoListen ? Colors.greenAccent : Colors.white38,
                          ),
                          onPressed: () {
                            voice.autoListen = !voice.autoListen;
                          },
                          tooltip: voice.autoListen ? 'Sürekli dinleme açık' : 'Sürekli dinleme kapalı',
                        ),
                        IconButton(
                          icon: Icon(
                            _showTextInput ? Icons.keyboard_hide : Icons.keyboard,
                            color: Colors.white70,
                          ),
                          onPressed: () {
                            setState(() => _showTextInput = !_showTextInput);
                          },
                          tooltip: 'Yazarak sor',
                        ),
                        IconButton(
                          icon: const Icon(Icons.settings, color: Colors.white70),
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const AdminLoginScreen()),
                            );
                          },
                          tooltip: 'Yönetim Paneli',
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Main content
              Expanded(
                child: isLandscape ? _buildLandscape(voice, chat) : _buildPortrait(voice, chat),
              ),

              // Text input (optional)
              if (_showTextInput)
                Container(
                  padding: const EdgeInsets.all(12),
                  color: Colors.black26,
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _textController,
                          style: const TextStyle(color: Colors.white),
                          decoration: InputDecoration(
                            hintText: 'Mesajını yaz...',
                            hintStyle: const TextStyle(color: Colors.white54),
                            filled: true,
                            fillColor: Colors.white12,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(25),
                              borderSide: BorderSide.none,
                            ),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          ),
                          onSubmitted: _sendText,
                        ),
                      ),
                      const SizedBox(width: 8),
                      CircleAvatar(
                        backgroundColor: const Color(0xFF4CAF50),
                        child: IconButton(
                          icon: const Icon(Icons.send, color: Colors.white),
                          onPressed: () => _sendText(_textController.text),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  MascotType _getMascotType() {
    final storage = context.read<StorageService>();
    switch (storage.selectedMascot) {
      case 'cat': return MascotType.cat;
      case 'owl': return MascotType.owl;
      case 'alien': return MascotType.alien;
      default: return MascotType.robot;
    }
  }

  double _getMascotSize(bool isLandscape) {
    final storage = context.read<StorageService>();
    final screenSize = MediaQuery.of(context).size;
    switch (storage.mascotSize) {
      case 'small':
        return isLandscape ? 120 : 160;
      case 'large':
        return isLandscape ? 280 : (screenSize.width * 0.7).clamp(280, 450);
      case 'fullscreen':
        // Truly responsive: use the majority of available screen space
        final available = isLandscape
            ? screenSize.height * 0.85
            : screenSize.width * 0.95;
        // No upper clamp - fill the screen
        return available.clamp(200, double.infinity).toDouble();
      default: // medium
        return isLandscape ? 180 : 220;
    }
  }

  bool _getMascotHeadOnly() {
    final storage = context.read<StorageService>();
    return storage.mascotHeadOnly;
  }

  String _getChatDisplayMode() {
    final storage = context.read<StorageService>();
    return storage.chatDisplayMode;
  }

  bool _isFullscreenMascot() {
    final storage = context.read<StorageService>();
    return storage.mascotSize == 'fullscreen';
  }

  Widget _buildPortrait(VoiceService voice, ChatService chat) {
    final storage = context.read<StorageService>();
    final chatMode = _getChatDisplayMode();
    final isHidden = chatMode == 'hidden';
    final isCompact = chatMode == 'compact';
    final chatPos = storage.chatPosition; // center, top, bottom
    final isFullscreen = _isFullscreenMascot();
    // When chat is hidden, use larger mascot
    final mascotSize = isHidden ? _getMascotSize(false) * 1.4 : _getMascotSize(false);

    // For fullscreen, wrap mascot in Expanded+FittedBox to fill available space
    Widget mascotWidget;
    if (isFullscreen) {
      mascotWidget = Expanded(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final available = constraints.biggest;
            final fitSize = (available.width < available.height ? available.width : available.height) * 0.95;
            return Center(
              child: MascotWidget(
                voiceState: voice.state,
                size: fitSize.clamp(100, double.infinity).toDouble(),
                mascotType: _getMascotType(),
                headOnly: _getMascotHeadOnly(),
              ),
            );
          },
        ),
      );
    } else {
      mascotWidget = MascotWidget(
        voiceState: voice.state,
        size: mascotSize,
        mascotType: _getMascotType(),
        headOnly: _getMascotHeadOnly(),
      );
    }

    final speechBubble = !isHidden
        ? _buildSpeechBubble(chat.lastBotMessage, compact: isCompact)
        : const SizedBox.shrink();

    final recognizedText = (voice.lastRecognizedText.isNotEmpty && voice.state == VoiceState.listening)
        ? Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              '"${voice.lastRecognizedText}"',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 14,
                fontStyle: FontStyle.italic,
              ),
              textAlign: TextAlign.center,
            ),
          )
        : const SizedBox.shrink();

    final studentIndicator = chat.activeStudent != null
        ? Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              '👤 ${chat.activeStudent!.fullName}',
              style: const TextStyle(color: Colors.white54, fontSize: 12),
            ),
          )
        : const SizedBox.shrink();

    final micButton = !voice.autoListen
        ? Column(children: [_buildMicButton(voice, chat), const SizedBox(height: 20)])
        : const SizedBox.shrink();

    final statusText = storage.showStatusText
        ? Column(children: [_buildStatusText(voice), const SizedBox(height: 16)])
        : const SizedBox(height: 16);

    if (chatPos == 'top' && !isHidden) {
      return Column(
        children: [
          const SizedBox(height: 8),
          speechBubble,
          const SizedBox(height: 10),
          if (isFullscreen)
            mascotWidget
          else
            Expanded(child: Center(child: mascotWidget)),
          recognizedText,
          studentIndicator,
          micButton,
          statusText,
        ],
      );
    } else if (chatPos == 'bottom' && !isHidden) {
      return Column(
        children: [
          if (isFullscreen)
            mascotWidget
          else ...[
            const Spacer(),
            mascotWidget,
            recognizedText,
            const Spacer(),
          ],
          studentIndicator,
          speechBubble,
          const SizedBox(height: 10),
          micButton,
          statusText,
        ],
      );
    }

    // Default: center (original layout)
    return Column(
      children: [
        if (!isFullscreen && isHidden) const Spacer(),

        if (isFullscreen)
          mascotWidget
        else
          mascotWidget,

        if (!isHidden) ...[
          const SizedBox(height: 10),
          speechBubble,
        ],

        const SizedBox(height: 4),
        recognizedText,

        if (!isFullscreen) const Spacer(),

        studentIndicator,
        micButton,
        statusText,
      ],
    );
  }

  Widget _buildLandscape(VoiceService voice, ChatService chat) {
    final storage = context.read<StorageService>();
    final chatMode = _getChatDisplayMode();
    final isHidden = chatMode == 'hidden';
    final isCompact = chatMode == 'compact';
    final isFullscreen = _isFullscreenMascot();
    final mascotSize = isHidden ? _getMascotSize(true) * 1.5 : _getMascotSize(true);

    Widget buildMascot(double size) {
      if (isFullscreen) {
        return Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final available = constraints.biggest;
              final fitSize = (available.width < available.height ? available.width : available.height) * 0.9;
              return Center(
                child: MascotWidget(
                  voiceState: voice.state,
                  size: fitSize.clamp(100, double.infinity).toDouble(),
                  mascotType: _getMascotType(),
                  headOnly: _getMascotHeadOnly(),
                ),
              );
            },
          ),
        );
      }
      return MascotWidget(
        voiceState: voice.state,
        size: size,
        mascotType: _getMascotType(),
        headOnly: _getMascotHeadOnly(),
      );
    }

    if (isHidden) {
      return Column(
        children: [
          if (isFullscreen)
            buildMascot(mascotSize)
          else ...[
            const Spacer(),
            buildMascot(mascotSize),
            const Spacer(),
          ],
          if (chat.activeStudent != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '👤 ${chat.activeStudent!.fullName}',
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (!voice.autoListen) _buildMicButton(voice, chat),
              const SizedBox(width: 16),
              if (storage.showStatusText) _buildStatusText(voice),
            ],
          ),
          const SizedBox(height: 8),
        ],
      );
    }

    if (isCompact) {
      return Row(
        children: [
          Expanded(
            flex: 3,
            child: isFullscreen
                ? LayoutBuilder(
                    builder: (context, constraints) {
                      final fitSize = (constraints.maxWidth < constraints.maxHeight
                              ? constraints.maxWidth
                              : constraints.maxHeight) * 0.9;
                      return Center(
                        child: MascotWidget(
                          voiceState: voice.state,
                          size: fitSize.clamp(100, double.infinity).toDouble(),
                          mascotType: _getMascotType(),
                          headOnly: _getMascotHeadOnly(),
                        ),
                      );
                    },
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      MascotWidget(
                        voiceState: voice.state,
                        size: (mascotSize * 1.2).clamp(100, 350).toDouble(),
                        mascotType: _getMascotType(),
                        headOnly: _getMascotHeadOnly(),
                      ),
                    ],
                  ),
          ),
          Expanded(
            flex: 2,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                const Spacer(),
                _buildSpeechBubble(chat.lastBotMessage, compact: true),
                const SizedBox(height: 10),
                if (chat.activeStudent != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '👤 ${chat.activeStudent!.fullName}',
                      style: const TextStyle(color: Colors.white54, fontSize: 11),
                    ),
                  ),
                if (!voice.autoListen)
                  _buildMicButton(voice, chat),
                const SizedBox(height: 6),
                if (storage.showStatusText) _buildStatusText(voice),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ],
      );
    }

    // Default: normal layout
    return Row(
      children: [
        Expanded(
          child: isFullscreen
              ? LayoutBuilder(
                  builder: (context, constraints) {
                    final fitSize = (constraints.maxWidth < constraints.maxHeight
                            ? constraints.maxWidth
                            : constraints.maxHeight) * 0.9;
                    return Center(
                      child: MascotWidget(
                        voiceState: voice.state,
                        size: fitSize.clamp(100, double.infinity).toDouble(),
                        mascotType: _getMascotType(),
                        headOnly: _getMascotHeadOnly(),
                      ),
                    );
                  },
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    MascotWidget(
                      voiceState: voice.state,
                      size: mascotSize,
                      mascotType: _getMascotType(),
                      headOnly: _getMascotHeadOnly(),
                    ),
                  ],
                ),
        ),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildSpeechBubble(chat.lastBotMessage),
              const SizedBox(height: 12),
              if (chat.activeStudent != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    '👤 ${chat.activeStudent!.fullName}',
                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                ),
              if (!voice.autoListen)
                _buildMicButton(voice, chat),
              const SizedBox(height: 10),
              if (storage.showStatusText) _buildStatusText(voice),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSpeechBubble(String text, {bool compact = false}) {
    final storage = context.read<StorageService>();
    final fontSize = compact ? (storage.chatTextSize * 0.8).toDouble() : storage.chatTextSize.toDouble();
    return Container(
      margin: EdgeInsets.symmetric(horizontal: compact ? 12 : 24),
      padding: EdgeInsets.all(compact ? 10 : 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(compact ? 14 : 20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.2),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: fontSize,
          color: const Color(0xFF1A237E),
          fontWeight: FontWeight.w500,
        ),
        textAlign: TextAlign.center,
        maxLines: compact ? 3 : null,
        overflow: compact ? TextOverflow.ellipsis : null,
      ),
    );
  }

  Widget _buildMicButton(VoiceService voice, ChatService chat) {
    final isListening = voice.state == VoiceState.listening;
    final isSpeaking = voice.state == VoiceState.speaking;

    return GestureDetector(
      onTap: () async {
        if (isListening) {
          await voice.stopListening();
        } else if (isSpeaking) {
          await voice.stopSpeaking();
        } else {
          await chat.startListening();
        }
      },
      child: AnimatedBuilder(
        animation: _pulseAnimation,
        builder: (context, child) {
          return Container(
            width: 80 * (isListening ? _pulseAnimation.value : 1.0),
            height: 80 * (isListening ? _pulseAnimation.value : 1.0),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isListening
                  ? const Color(0xFFFF5722)
                  : isSpeaking
                      ? const Color(0xFFFF9800)
                      : const Color(0xFF4CAF50),
              boxShadow: [
                BoxShadow(
                  color: (isListening
                          ? const Color(0xFFFF5722)
                          : isSpeaking
                              ? const Color(0xFFFF9800)
                              : const Color(0xFF4CAF50))
                      .withOpacity(0.4),
                  blurRadius: isListening ? 20 : 10,
                  spreadRadius: isListening ? 5 : 2,
                ),
              ],
            ),
            child: Icon(
              isListening
                  ? Icons.mic
                  : isSpeaking
                      ? Icons.volume_up
                      : Icons.mic_none,
              color: Colors.white,
              size: 36,
            ),
          );
        },
      ),
    );
  }

  Widget _buildStatusText(VoiceService voice) {
    String statusText;
    switch (voice.state) {
      case VoiceState.listening:
        statusText = '🎤 Seni dinliyorum...';
        break;
      case VoiceState.thinking:
        statusText = '💭 Düşünüyorum...';
        break;
      case VoiceState.speaking:
        statusText = '🔊 Konuşuyorum...';
        break;
      case VoiceState.idle:
        statusText = voice.autoListen
            ? '👂 Sürekli dinleme açık - konuşmaya başla!'
            : 'Mikrofona dokun ve konuş!';
        break;
    }

    return Text(
      statusText,
      style: const TextStyle(
        color: Colors.white70,
        fontSize: 14,
      ),
    );
  }

  void _sendText(String text) {
    if (text.trim().isEmpty) return;
    _textController.clear();
    final chat = context.read<ChatService>();
    chat.handleTextInput(text.trim());
  }
}
