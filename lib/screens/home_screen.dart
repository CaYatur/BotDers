import 'dart:math' as math;
import 'dart:async';

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/face_config.dart';
import '../models/subtitle_hold.dart';
import '../services/voice_service.dart';
import '../models/bot_profile.dart';
import '../services/ambient_service.dart';
import '../services/chat_service.dart';
import '../services/presence_service.dart';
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
  final SubtitleHold _subtitleHold = SubtitleHold();
  Timer? _subtitleTimer;
  Timer? _cornerTimer;
  int? _cornerPointer;
  Offset _cornerStart = Offset.zero;
  Alignment? _cornerHolding;
  DateTime _cornerHoldEndedAt = DateTime.fromMillisecondsSinceEpoch(0);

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
    // Saat, gece görünümü ve özel gün görünümü için ara ara yenile
    _clockTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _subtitleTimer?.cancel();
    _cornerTimer?.cancel();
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

  Offset? _touchGaze;
  DateTime _touchAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// Yüze dokunulunca gözler o noktaya baksın.
  void _rememberTouch(Offset local, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    _touchGaze = Offset((local.dx / size.width) * 2 - 1, (local.dy / size.height) * 2 - 1);
    _touchAt = DateTime.now();
  }

  Offset? _gaze(BotProfile p, PresenceService presence) {
    final i = p.interaction;
    if (i.eyesFollowTouch && _touchGaze != null && DateTime.now().difference(_touchAt).inMilliseconds < 2500) {
      return _touchGaze;
    }
    if (i.eyesFollowFace && p.feature('presenceCamera')) {
      final f = presence.recentFace;
      if (f != null) return Offset(i.mirrorFaceGaze ? f.dx : -f.dx, f.dy);
    }
    return null;
  }

  /// Dokunuşun ortak ilk adımları: uyandır, şarkıyı / konuşmayı durdur. Bir şey yaptıysa true.
  Future<bool> _touchPrelude() async {
    final robot = context.read<RobotState>();
    final music = context.read<MusicService>();
    final voice = context.read<VoiceService>();
    final chat = context.read<ChatService>();
    if (robot.isSleeping) {
      robot.wakeFor(const Duration(minutes: 3));
      voice.resumeListening();
      await chat.greet();
      return true;
    }
    if (music.isActive) {
      await music.stop();
      return true;
    }
    if (voice.state == VoiceState.speaking) {
      await voice.stopSpeaking();
      return true;
    }
    return false;
  }

  Future<void> _runTouch(String action) async {
    final profiles = context.read<ProfileService>();
    final robot = context.read<RobotState>();
    final chat = context.read<ChatService>();
    if (action == 'none') return;
    if (await _touchPrelude()) return;
    robot.markInteraction();
    final te = emotionFromName(profiles.profile.interaction.touchEmotion, Emotion.happy);
    if (action == 'listen') {
      if (!profiles.feature('touchToTalk')) {
        robot.setEmotion(te, hold: const Duration(milliseconds: 1500));
        return;
      }
      robot.openSession(profiles.profile.conversation.sessionSeconds);
      robot.setEmotion(Emotion.listening, hold: const Duration(seconds: 2));
      await chat.startListening();
      return;
    }
    robot.setEmotion(te, hold: const Duration(milliseconds: 1200));
    await chat.runTouchAction(action);
  }

  /// Gizli köşede basılı tutma. Ham dokunuş olaylarıyla çalışır, yüzün kendi
  /// dokunma / basılı tutma hareketleriyle yarışmaz; böylece yüzün "basılı tut"
  /// tepkisi köşedeki tutmayı bozmaz.
  Widget _hiddenCorner({required Alignment alignment, required int holdSeconds, required VoidCallback onHold}) {
    final holding = _cornerHolding == alignment;
    return Align(
      alignment: alignment,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (e) {
          if (_cornerPointer != null) return;
          _cornerPointer = e.pointer;
          _cornerStart = e.position;
          _cornerTimer?.cancel();
          setState(() => _cornerHolding = alignment);
          _cornerTimer = Timer(Duration(seconds: holdSeconds), () {
            if (!mounted || _cornerPointer != e.pointer) return;
            _endCornerHold();
            onHold();
          });
        },
        onPointerMove: (e) {
          if (e.pointer == _cornerPointer && (e.position - _cornerStart).distance > 40) _endCornerHold();
        },
        onPointerUp: (e) {
          if (e.pointer == _cornerPointer) _endCornerHold();
        },
        onPointerCancel: (e) {
          if (e.pointer == _cornerPointer) _endCornerHold();
        },
        child: SizedBox(
          width: 110,
          height: 110,
          child: holding
              ? Center(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: Duration(seconds: holdSeconds),
                    builder: (_, v, __) => SizedBox(
                      width: 46,
                      height: 46,
                      child: CircularProgressIndicator(
                        value: v,
                        strokeWidth: 4,
                        color: Colors.white70,
                        backgroundColor: Colors.white12,
                      ),
                    ),
                  ),
                )
              : null,
        ),
      ),
    );
  }

  void _endCornerHold() {
    _cornerTimer?.cancel();
    _cornerTimer = null;
    final wasHolding = _cornerPointer != null;
    _cornerPointer = null;
    if (wasHolding) _cornerHoldEndedAt = DateTime.now();
    if (mounted && _cornerHolding != null) setState(() => _cornerHolding = null);
  }

  /// Gizli köşedeki tutma, yüzün kendi dokunma tepkilerini tetiklemesin.
  bool get _cornerBusy =>
      _cornerPointer != null || DateTime.now().difference(_cornerHoldEndedAt).inMilliseconds < 400;

  String _heldSubtitle(String live, bool isSpeech, ScreenSettings sc) {
    final now = DateTime.now();
    final text = _subtitleHold.update(
      live,
      isSpeech: isSpeech,
      now: now,
      lingerSeconds: sc.subtitleLingerSeconds,
      readTime: sc.subtitleReadTime,
    );
    _subtitleTimer?.cancel();
    final r = _subtitleHold.remaining(now);
    if (r != null) {
      _subtitleTimer = Timer(r + const Duration(milliseconds: 50), () {
        if (mounted) setState(() {});
      });
    }
    return text;
  }

  Widget _buildFaceMode(BuildContext context) {
    final voice = context.watch<VoiceService>();
    final chat = context.watch<ChatService>();
    final robot = context.watch<RobotState>();
    final music = context.watch<MusicService>();
    final scheduler = context.watch<SchedulerService>();
    final profiles = context.watch<ProfileService>();
    final presence = context.watch<PresenceService>();
    final ambient = context.watch<AmbientService>();
    final p = profiles.profile;
    final emotion = _faceEmotion(voice, robot, music);
    final face = p.face.forTime(DateTime.now());
    final party = p.partyDay(DateTime.now());
    final bgImage = face.bgStyle == 'image' ? profiles.imagePath(face.bgImage) : null;
    final sc = p.screen;
    final inter = p.interaction;
    final wakeMode = p.feature('wakeWord') && p.feature('wakeHint') && !robot.isSleeping && !p.aiActive;
    final badgesShown = robot.timerActive || robot.gameBadge.isNotEmpty || wakeMode;

    String subtitle = '';
    if (p.feature('subtitles')) {
      var live = '';
      var isSpeech = true;
      if (robot.announcing && scheduler.speakingText.isNotEmpty) {
        live = scheduler.speakingText;
      } else if (music.isActive && music.current != null) {
        live = '♪ ${music.current!.name} ♪';
        isSpeech = false;
      } else if (voice.state == VoiceState.speaking) {
        live = chat.lastBotMessage;
      }
      subtitle = _heldSubtitle(live, isSpeech, sc);
    }
    final now = DateTime.now();
    const months = ['Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', 'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık'];
    const days = ['Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar'];
    final clock = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final dateText = '${now.day} ${months[now.month - 1]} ${days[now.weekday - 1]}';
    final subColor = colorFromHex(sc.subtitleColor, Colors.white);
    final showNotices = p.feature('noticeBoard') && sc.notices.isNotEmpty && subtitle.isEmpty;
    final hold = p.kiosk.adminHoldSeconds.clamp(1, 15);
    // Yüzün altyazıya ve panoya girmemesi için altta ayrılan yer
    double bottomReserve = 0;
    if (p.feature('subtitles') && sc.subtitlePosition != 'top') {
      bottomReserve = SubtitleBox.reservedHeight(p.subtitleSize.toDouble()) + 18;
    }
    if (p.feature('noticeBoard') && sc.notices.isNotEmpty) {
      bottomReserve = math.max(bottomReserve, sc.noticeSize * 1.6 + 30);
    }
    final topReserve = p.feature('clock') && sc.clockPosition == 'topCenter'
        ? sc.clockSize * (sc.clockShowDate ? 1.8 : 1.3) + 14
        : 0.0;

    return Scaffold(
      backgroundColor: face.bgBottom,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (bgImage != null) Image.file(File(bgImage), fit: BoxFit.cover, gaplessPlayback: true),
          LayoutBuilder(
            builder: (ctx, box) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _rememberTouch(d.localPosition, box.biggest),
              onTap: () {
                if (!_cornerBusy) _runTouch(inter.tapAction);
              },
              onDoubleTap: inter.doubleTapAction == 'none'
                  ? null
                  : () {
                      if (!_cornerBusy) _runTouch(inter.doubleTapAction);
                    },
              onLongPressStart: (d) => _rememberTouch(d.localPosition, box.biggest),
              onLongPress: inter.longPressAction == 'none'
                  ? null
                  : () {
                      if (!_cornerBusy) _runTouch(inter.longPressAction);
                    },
              child: RobotFace(
                config: face,
                emotion: emotion,
                listening: voice.state == VoiceState.listening,
                mouthLevel: () => voice.mouthLevel,
                micLevel: () => voice.micLevel,
                party: party,
                gazeTarget: () => _gaze(p, presence),
                bottomReserve: bottomReserve,
                topReserve: topReserve,
              ),
            ),
          ),

          if (subtitle.isNotEmpty)
            Positioned(
              left: 24,
              right: 24,
              bottom: sc.subtitlePosition == 'top' ? null : 18,
              top: sc.subtitlePosition == 'top' ? 70 : null,
              child: IgnorePointer(
                child: SubtitleBox(
                  text: subtitle,
                  fontSize: p.subtitleSize.toDouble(),
                  color: subColor,
                  bgOpacity: sc.subtitleBgOpacity,
                  accent: face.eyeColor,
                ),
              ),
            ),

          if (showNotices)
            Positioned(
              left: 24,
              right: 24,
              bottom: 18,
              child: IgnorePointer(
                child: _NoticeTicker(
                  notices: sc.notices.map(profiles.fill).toList(),
                  seconds: sc.noticeSeconds,
                  size: sc.noticeSize,
                  color: face.eyeColor,
                ),
              ),
            ),

          if (p.feature('noiseWarning') && p.noise.showMeter && ambient.measuring)
            Positioned(
              left: 18,
              top: 70,
              bottom: 70,
              child: IgnorePointer(child: _NoiseMeter(level: ambient.noiseLevel, color: face.eyeColor)),
            ),

          if (p.feature('clock'))
            Positioned(
              top: sc.clockPosition.startsWith('top') ? 14 : null,
              bottom: sc.clockPosition.startsWith('bottom') ? 14 : null,
              right: sc.clockPosition.endsWith('Right') ? 22 : null,
              left: sc.clockPosition.endsWith('Left') ? 22 : (sc.clockPosition == 'topCenter' ? 0 : null),
              width: sc.clockPosition == 'topCenter' ? MediaQuery.of(context).size.width : null,
              child: IgnorePointer(
                child: Column(
                  crossAxisAlignment: sc.clockPosition.endsWith('Left')
                      ? CrossAxisAlignment.start
                      : sc.clockPosition == 'topCenter'
                          ? CrossAxisAlignment.center
                          : CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      clock,
                      style: TextStyle(
                        color: face.eyeColor.withValues(alpha: 0.75),
                        fontSize: sc.clockSize,
                        fontWeight: FontWeight.w300,
                      ),
                    ),
                    if (sc.clockShowDate)
                      Text(
                        dateText,
                        style: TextStyle(color: face.eyeColor.withValues(alpha: 0.6), fontSize: sc.clockSize * 0.45),
                      ),
                  ],
                ),
              ),
            ),

          if (robot.timerActive || robot.gameBadge.isNotEmpty || wakeMode)
            Positioned(
              top: 14,
              left: 90,
              right: 90,
              child: IgnorePointer(
                child: Center(
                  child: Wrap(
                    spacing: 10,
                    children: [
                      if (robot.timerActive) _TimerBadge(robot: robot, color: face.eyeColor),
                      if (robot.gameBadge.isNotEmpty)
                        _Chip(icon: Icons.emoji_events, text: robot.gameBadge, color: face.eyeColor),
                      // Mikrofondan ses gelmiyorsa robot duyamaz: bunu yüzde açıkça göster.
                      if (voice.micDiag.permissionDenied || voice.micDiag.captureFailed)
                        _Chip(
                            icon: Icons.mic_off,
                            text: voice.micDiag.permissionDenied
                                ? 'Mikrofon izni yok, duyamıyorum'
                                : 'Mikrofondan ses alamıyorum',
                            color: Colors.redAccent,
                            small: true)
                      // Ses modelleri açılırken henüz dinleyemez: bunu açıkça göster.
                      else if (voice.isLoadingModels)
                        _Chip(
                            icon: Icons.hourglass_top,
                            text: 'Hazırlanıyorum, birazdan dinleyeceğim',
                            color: face.eyeColor.withValues(alpha: 0.75),
                            small: true)
                      // İsimle uyandırma açıkken: adını mı bekliyor, yoksa dinliyor mu?
                      else if (wakeMode)
                        robot.inSession
                            ? _Chip(icon: Icons.hearing, text: 'Dinliyorum', color: face.eyeColor, small: true)
                            : _Chip(
                                icon: Icons.record_voice_over,
                                text: 'Adımı söyle: ${p.botName}',
                                color: face.eyeColor.withValues(alpha: 0.75),
                                small: true),
                    ],
                  ),
                ),
              ),
            ),

          if (robot.hint.isNotEmpty)
            Positioned(
              top: (badgesShown ? 64 : 14) + (robot.banner.isNotEmpty ? 44 : 0),
              left: 40,
              right: 40,
              child: IgnorePointer(
                child: Center(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: Container(
                      key: ValueKey(robot.hint),
                      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: face.eyeColor.withValues(alpha: 0.7), width: 2),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.record_voice_over, color: face.eyeColor, size: 30),
                          const SizedBox(width: 12),
                          Flexible(
                            child: Text(
                              robot.hint,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

          if (robot.banner.isNotEmpty)
            Positioned(
              top: badgesShown ? 64 : 14,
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
    final quick = context.read<ProfileService>().profile.quickPhrases;
    return Container(
      padding: const EdgeInsets.all(12),
      color: Colors.black54,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (quick.isNotEmpty)
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final q in quick)
                      Padding(
                        padding: const EdgeInsets.only(right: 8, bottom: 8),
                        child: ActionChip(
                          label: Text(q, maxLines: 1),
                          onPressed: () => context.read<ChatService>().say(q),
                        ),
                      ),
                  ],
                ),
              ),
            Row(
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
        statusText = voice.micDiag.permissionDenied
            ? '🚫 Mikrofon izni yok: tablet ayarlarından izin verin'
            : voice.micDiag.captureFailed
                ? '🚫 Mikrofondan ses alamıyorum (Yönetim > Dinleme)'
                : voice.isLoadingModels
            ? '⏳ Ses modelleri hazırlanıyor, birazdan dinleyeceğim...'
            : !voice.canListen
                ? 'Ses tanıma modeli kurulu değil'
                : voice.autoListen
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


/// Ekranın üstündeki küçük bilgi etiketi (oyun skoru gibi).
class _Chip extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  final bool small;
  const _Chip({required this.icon, required this.text, required this.color, this.small = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, color: color, size: small ? 20 : 26),
        const SizedBox(width: 8),
        Text(text, style: TextStyle(color: color, fontSize: small ? 18 : 24, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

/// Sayaç: her saniye kendini yeniler, geri sayımı ve ilerleme halkasını gösterir.
class _TimerBadge extends StatefulWidget {
  final RobotState robot;
  final Color color;
  const _TimerBadge({required this.robot, required this.color});

  @override
  State<_TimerBadge> createState() => _TimerBadgeState();
}

class _TimerBadgeState extends State<_TimerBadge> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.robot.timerRemaining ?? Duration.zero;
    final total = widget.robot.timerTotalSeconds;
    final progress = total <= 0 ? 0.0 : (r.inSeconds / total).clamp(0.0, 1.0);
    final h = r.inHours;
    final m = r.inMinutes % 60;
    final sec = r.inSeconds % 60;
    final txt = h > 0
        ? '$h:${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}'
        : '${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}';
    final warn = r.inSeconds <= 10;
    final c = warn ? Colors.orangeAccent : widget.color;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 6, 18, 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: c.withValues(alpha: 0.6)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          width: 34,
          height: 34,
          child: CircularProgressIndicator(value: progress, strokeWidth: 4, color: c, backgroundColor: c.withValues(alpha: 0.2)),
        ),
        const SizedBox(width: 10),
        Text(txt,
            style: TextStyle(color: c, fontSize: 30, fontWeight: FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()])),
      ]),
    );
  }
}


/// Ekran panosu: yazıları sırayla, yumuşak geçişle gösterir.
class _NoticeTicker extends StatefulWidget {
  final List<String> notices;
  final int seconds;
  final double size;
  final Color color;
  const _NoticeTicker({required this.notices, required this.seconds, required this.size, required this.color});

  @override
  State<_NoticeTicker> createState() => _NoticeTickerState();
}

class _NoticeTickerState extends State<_NoticeTicker> {
  int _i = 0;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _restart();
  }

  @override
  void didUpdateWidget(covariant _NoticeTicker old) {
    super.didUpdateWidget(old);
    if (old.seconds != widget.seconds) _restart();
  }

  void _restart() {
    _t?.cancel();
    _t = Timer.periodic(Duration(seconds: widget.seconds), (_) {
      if (mounted) setState(() => _i++);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.notices.isEmpty) return const SizedBox.shrink();
    final text = widget.notices[_i % widget.notices.length];
    return Center(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 600),
        child: Container(
          key: ValueKey(text),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: widget.color.withValues(alpha: 0.5)),
          ),
          child: Text(
            text,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: Colors.white, fontSize: widget.size, fontWeight: FontWeight.w500),
          ),
        ),
      ),
    );
  }
}

/// Gürültü göstergesi: dikey çubuk; yeşil → sarı → kırmızı.
class _NoiseMeter extends StatelessWidget {
  final double level;
  final Color color;
  const _NoiseMeter({required this.level, required this.color});

  @override
  Widget build(BuildContext context) {
    final c = level < 0.55
        ? Colors.greenAccent
        : level < 0.75
            ? Colors.amberAccent
            : Colors.redAccent;
    return Container(
      width: 14,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      alignment: Alignment.bottomCenter,
      child: FractionallySizedBox(
        heightFactor: level.clamp(0.02, 1.0),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(7)),
        ),
      ),
    );
  }
}


/// Robotun konuştuğu cümle. Yerini önceden ayırır (yüz buraya girmez); uzun cümlede
/// yazı küçülür, böylece kutu taşmaz ve cümle kesilmez.
class SubtitleBox extends StatelessWidget {
  final String text;
  final double fontSize;
  final Color color;
  final double bgOpacity;
  final Color accent;
  const SubtitleBox({
    super.key,
    required this.text,
    required this.fontSize,
    required this.color,
    required this.bgOpacity,
    required this.accent,
  });

  static const double _lineHeight = 1.25;
  static const double _vPad = 12;

  /// Altyazı için ayrılan yükseklik: tam boyda iki satır.
  static double reservedHeight(double fontSize) => fontSize * _lineHeight * 2 + _vPad * 2;

  /// Metnin [maxWidth] içine, [maxHeight] yüksekliği aşmadan sığacağı yazı boyu.
  static double fitFontSize(String text, double fontSize, double maxWidth, double maxHeight) {
    var size = fontSize;
    final minSize = math.max(12.0, fontSize * 0.55);
    while (size > minSize) {
      final tp = TextPainter(
        text: TextSpan(text: text, style: TextStyle(fontSize: size, fontWeight: FontWeight.w600, height: _lineHeight)),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: maxWidth);
      if (tp.height <= maxHeight) break;
      size -= 1;
    }
    return size;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (ctx, box) {
      final maxW = math.min(box.maxWidth, 1100.0);
      const hPad = 26.0;
      final size = fitFontSize(text, fontSize, maxW - hPad * 2, fontSize * _lineHeight * 2);
      return Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxW),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: hPad, vertical: _vPad),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: bgOpacity),
              borderRadius: BorderRadius.circular(fontSize * 0.9 + _vPad),
              border: Border.all(color: accent.withValues(alpha: 0.35), width: 1.5),
            ),
            child: Text(
              text,
              textAlign: TextAlign.center,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: color, fontSize: size, fontWeight: FontWeight.w600, height: _lineHeight),
            ),
          ),
        ),
      );
    });
  }
}
