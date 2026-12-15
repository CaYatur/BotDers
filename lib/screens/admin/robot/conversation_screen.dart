import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../services/heard_log.dart';
import '../../../services/profile_service.dart';
import '../../../services/voice_service.dart';
import '../../../services/storage_service.dart';
import 'common.dart';

/// Botun adı, selamlaşma, anlamadım cevapları, isimle uyandırma, dinleme hassasiyeti ve ses düzeyleri.
class ConversationScreen extends StatefulWidget {
  const ConversationScreen({super.key});

  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen> {
  late final TextEditingController _name;

  /// "Bunu ad olarak say" ile yanlış yazım eklenince yanlış yazımlar alanı yenilensin.
  int _aliasRev = 0;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: context.read<ProfileService>().botName);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// Son duyulanlar: neyi duydu, ne yaptı, neden cevap vermedi.
  Widget _heardSection(ProfileService profiles) {
    return ListenableBuilder(
      listenable: HeardLog.instance,
      builder: (context, _) {
        final entries = HeardLog.instance.entries;
        final c = profiles.profile.conversation;
        String two(int v) => v.toString().padLeft(2, '0');
        return SectionCard(
          title: 'Son duyulanlar',
          subtitle: 'Robotun son duyduğu cümleler ve her birine ne yaptığı. "Neden cevap vermedi?" sorusunun cevabı burada. '
              'Adı yanlış duyduğu bir cümlede "Bunu ad olarak say"a basarsanız o yazım bir daha ad sayılır.',
          icon: Icons.history,
          children: [
            if (entries.isEmpty)
              const Text('Henüz bir şey duyulmadı.', style: TextStyle(color: Colors.black54))
            else
              for (final e in entries.take(25))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Text('${two(e.at.hour)}:${two(e.at.minute)}:${two(e.at.second)}',
                      style: const TextStyle(fontFeatures: [], color: Colors.black54)),
                  title: Text('"${e.text}"'),
                  subtitle: Text(e.outcome),
                  trailing: e.nameMissing && _firstWords(e.text).isNotEmpty
                      ? TextButton(
                          onPressed: () {
                            final alias = _firstWords(e.text);
                            if (!c.wakeAliases.any((a) => a.toLowerCase() == alias.toLowerCase())) {
                              c.wakeAliases = [...c.wakeAliases, alias];
                              profiles.touch();
                            }
                            setState(() => _aliasRev++);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('"$alias" artık ad sayılacak (cümlenin başında).')),
                            );
                          },
                          child: Text('"${_firstWords(e.text)}" ad olsun'),
                        )
                      : null,
                ),
            if (entries.isNotEmpty)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: HeardLog.instance.clear,
                  icon: const Icon(Icons.delete_sweep),
                  label: const Text('Temizle'),
                ),
              ),
          ],
        );
      },
    );
  }

  /// Cümlenin ilk bir-iki kelimesi (ad yerine geçen yanlış yazım genelde baştadır).
  static String _firstWords(String text) {
    final w = text.replaceAll(RegExp(r'[.,!?;:]'), ' ').trim().split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
    if (w.isEmpty) return '';
    // "Bu can nasılsın" → "bu can"; "Tezcan nasılsın" → "tezcan"
    if (w.length >= 2 && w[0].length <= 3 && w[1].length <= 4) return '${w[0]} ${w[1]}';
    return w[0];
  }

  @override
  Widget build(BuildContext context) {
    final profiles = context.watch<ProfileService>();
    final voice = context.watch<VoiceService>();
    final p = profiles.profile;
    final c = p.conversation;

    return AdminPage(
      title: 'Konuşma ve Dinleme',
      children: [
        SectionCard(title: 'Botun adı', icon: Icons.badge, children: [
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Ad', border: OutlineInputBorder()),
            onChanged: (v) {
              if (v.trim().isEmpty) return;
              p.botName = v.trim();
              profiles.touch();
            },
          ),
          const SizedBox(height: 6),
          const Text('Cevaplarda {ad} yazan yere bu ad gelir.', style: TextStyle(color: Colors.black54, fontSize: 13)),
        ]),
        SectionCard(
          title: 'Selamlaşma',
          subtitle: 'Açılışta ve uykudan uyanınca söyler. {selam} yazarsanız saate göre "Günaydın / İyi günler / İyi akşamlar" olur.',
          icon: Icons.waving_hand,
          children: [
            LinesField(label: 'Selam cümleleri', lines: c.greetings, onChanged: (l) {
              c.greetings = l;
              profiles.touch();
            }),
          ],
        ),
        SectionCard(
          title: 'Bilmediği bir şey sorulunca',
          subtitle: '"Anlamayınca cevap ver" açıksa robot "anlamadım" demez; bilmediğini söyleyip rastgele bir etkinlik önerir '
              '("Sana bir bilmece sorayım mı?"). "Evet" denirse başlatır. Yalnızca açık özellikler önerilir, aynı öneri üst üste gelmez.',
          icon: Icons.help_outline,
          children: [
            LinesField(label: 'Giriş cümleleri', lines: c.unknownIntros, minLines: 2, onChanged: (l) {
              c.unknownIntros = l;
              profiles.touch();
            }),
            LinesField(
              label: 'Öneriler',
              hint: 'Her satır "tür: cümle". Türler: şaka, bilmece, yarışma, tahmin, bilgi, şarkı, matematik.',
              lines: c.topicOffers,
              minLines: 4,
              onChanged: (l) {
                c.topicOffers = l;
                profiles.touch();
              },
            ),
            LinesField(
              label: 'Önerilecek bir şey yoksa',
              hint: 'Bütün etkinlikler kapalıysa bunlardan biri söylenir.',
              lines: c.fallbacks,
              minLines: 2,
              onChanged: (l) {
                c.fallbacks = l;
                profiles.touch();
              },
            ),
          ],
        ),
        SectionCard(
          title: '"Neler yapabilirsin?" cevabı',
          subtitle: 'Soru-cevapta eylemi "Neler yapabildiğini anlat" olan madde bu cümleyi kullanır. {liste} yerine açık özelliklerden '
              'birkaçı gelir (ör. "şaka yapabilirim, bilmece sorabilirim ve sayı tahmin oyunu oynayabiliriz").',
          icon: Icons.auto_awesome,
          children: [
            LinesField(label: 'Cümleler', lines: c.capabilityIntros, minLines: 2, onChanged: (l) {
              c.capabilityIntros = l;
              profiles.touch();
            }),
          ],
        ),
        _heardSection(profiles),
        SectionCard(
          title: 'Hazır cümleler',
          subtitle: 'Öğretmenin tek dokunuşla söyletebileceği cümleler. Uzaktan panelde ve sağ üst köşedeki yazı kutusunda düğme olarak çıkar.',
          icon: Icons.campaign,
          children: [
            LinesField(label: 'Hazır cümleler', lines: p.quickPhrases, onChanged: (l) {
              p.quickPhrases = l;
              profiles.touch();
            }),
          ],
        ),
        SectionCard(
          title: 'Günün bilgisi',
          subtitle: '"Bana bir bilgi söyle" denince ve boşta konuşurken ara ara söyler. Her satır bir bilgi.',
          icon: Icons.lightbulb_outline,
          children: [
            LinesField(label: 'Bilgiler', lines: c.facts, minLines: 5, onChanged: (l) {
              c.facts = l;
              profiles.touch();
            }),
            const SizedBox(height: 8),
            LinesField(label: 'Giriş cümleleri (ör. "Biliyor musun?")', lines: c.factIntros, minLines: 2, onChanged: (l) {
              c.factIntros = l;
              profiles.touch();
            }),
          ],
        ),
        SectionCard(
          title: 'Dokunma tepkileri',
          subtitle: 'Yüzün ortasına basılı tutulunca bunlardan birini söyler.',
          icon: Icons.touch_app,
          children: [
            LinesField(label: 'Tepki cümleleri', lines: c.touchReactions, minLines: 2, onChanged: (l) {
              c.touchReactions = l;
              profiles.touch();
            }),
          ],
        ),
        SectionCard(
          title: 'Sayaç',
          subtitle: '"5 dakika sayaç kur" denince. {sure} yazan yere süre gelir.',
          icon: Icons.timer,
          children: [
            LinesField(label: 'Sayaç kurulunca', lines: c.timerStartReplies, minLines: 2, onChanged: (l) {
              c.timerStartReplies = l;
              profiles.touch();
            }),
            const SizedBox(height: 8),
            LinesField(label: 'Süre bitince', lines: c.timerEndPhrases, minLines: 2, onChanged: (l) {
              c.timerEndPhrases = l;
              profiles.touch();
            }),
          ],
        ),
        SectionCard(
          title: 'Kaydedilmeyecek cümleler',
          subtitle: '"Anlaşılmayan sorular" listesine düşmesini istemediğiniz cümleler (ör. gürültüden çıkan kelimeler).',
          icon: Icons.filter_alt_off,
          children: [
            LinesField(label: 'Yok sayılacaklar', lines: c.unknownLogIgnore, minLines: 2, onChanged: (l) {
              c.unknownLogIgnore = l;
              profiles.touch();
            }),
          ],
        ),
        SectionCard(
          title: 'Kendi kendine konuşma',
          subtitle: '"Boşta kendiliğinden konuşma" özelliği açıksa, kimse konuşmazken bu aralıkla söyler.',
          icon: Icons.chat_bubble_outline,
          children: [
            LinesField(label: 'Cümleler', lines: c.idlePhrases, onChanged: (l) {
              c.idlePhrases = l;
              profiles.touch();
            }),
            LabeledSlider(
              label: 'Aralık',
              value: c.idleIntervalMin.toDouble(),
              min: 2,
              max: 60,
              divisions: 58,
              format: (v) => '${v.round()} dk',
              onChanged: (v) {
                c.idleIntervalMin = v.round();
                profiles.touch();
              },
            ),
          ],
        ),
        SectionCard(
          title: 'İsimle uyandırma',
          subtitle: 'Özellik açıksa robot, adı söylenmeden gelen konuşmalara cevap vermez. '
              '"İzcan, saat kaç?" gibi. Ad söylendikten sonra belirtilen süre boyunca adsız da dinler.',
          icon: Icons.record_voice_over,
          children: [
            LinesField(
              label: 'Uyandırma kelimeleri',
              hint: 'Her satıra bir tane. Botun adı her zaman geçerlidir.',
              minLines: 2,
              lines: c.wakeWords,
              onChanged: (l) {
                c.wakeWords = l;
                profiles.touch();
              },
            ),
            LinesField(
              key: ValueKey('aliases$_aliasRev'),
              label: 'Ses tanımanın adı yanlış yazdığı hâller',
              hint: 'Her satıra bir tane (ör. "biz can", "tezcan"). Yalnızca cümlenin başında aranır. '
                  'Aşağıdaki "Son duyulanlar"dan tek dokunuşla eklenebilir.',
              minLines: 2,
              lines: c.wakeAliases,
              onChanged: (l) {
                c.wakeAliases = l;
                profiles.touch();
              },
            ),
            LinesField(
              label: 'Ses tanımanın yanlış yazdığı sözler',
              hint: 'Her satıra "yanlış = doğru" (ör. "marhaba = merhaba", "bendeyim = ben de iyiyim"). '
                  'Uygulama sık yanlış duyulmaların çoğunu zaten düzeltir; burası ek düzeltmeler içindir.',
              minLines: 2,
              lines: c.heardFixes,
              onChanged: (l) {
                c.heardFixes = l;
                profiles.touch();
              },
            ),
            LinesField(
              label: 'Ad duyulmayınca ekranda yazan uyarı',
              hint: '"Adı duyulmayınca ekranda uyar" özelliği açıksa. {ad} robotun adıdır.',
              minLines: 1,
              lines: c.wakeHints,
              onChanged: (l) {
                c.wakeHints = l;
                profiles.touch();
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Uyarıyı sesli de söyle'),
              subtitle: const Text('En fazla 45 saniyede bir. Kalabalıkta kapalı kalması önerilir.'),
              value: c.wakeHintSpoken,
              onChanged: (v) {
                c.wakeHintSpoken = v;
                profiles.touch();
              },
            ),
            LinesField(
              label: 'Sadece adı söylenince cevabı',
              minLines: 2,
              lines: c.wakeReplies,
              onChanged: (l) {
                c.wakeReplies = l;
                profiles.touch();
              },
            ),
            LabeledSlider(
              label: 'Sohbet süresi',
              value: c.sessionSeconds.toDouble(),
              min: 5,
              max: 120,
              divisions: 23,
              format: (v) => '${v.round()} sn',
              onChanged: (v) {
                c.sessionSeconds = v.round();
                profiles.touch();
              },
            ),
          ],
        ),
        SectionCard(title: 'Şakalar', icon: Icons.emoji_emotions, children: [
          LinesField(label: 'Şakalar', lines: c.jokes, onChanged: (l) {
            c.jokes = l;
            profiles.touch();
          }),
        ]),
        SectionCard(
          title: 'Şarkı isteği',
          subtitle: 'Bu sözler duyulunca şarkı çalar. Şarkıya özel kelimeler Müzik ekranında ayarlanır.',
          icon: Icons.music_note,
          children: [
            LinesField(label: 'Şarkı isteme sözleri', lines: c.songRequestWords, onChanged: (l) {
              c.songRequestWords = l;
              profiles.touch();
            }),
          ],
        ),
        SectionCard(
          title: 'Duyup anlayamayınca',
          subtitle: '"Duyup anlayamayınca tekrar iste" özelliği açıksa, konuşma duyulup yazıya dökülemediğinde bunlardan birini söyler.',
          icon: Icons.replay,
          children: [
            LinesField(label: 'Tekrar isteme cümleleri', lines: c.askRepeatPhrases, minLines: 2, onChanged: (l) {
              c.askRepeatPhrases = l;
              profiles.touch();
            }),
          ],
        ),
        SectionCard(
          title: 'Dinleme ve anlama',
          icon: Icons.hearing,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Ortam gürültüsüne göre otomatik ayarla'),
              subtitle: const Text('Önerilir. Robot ortamdaki sesi ölçer ve konuşmayı ondan ayırır.'),
              value: c.micAdaptive,
              onChanged: (v) {
                c.micAdaptive = v;
                profiles.touch();
              },
            ),
            if (c.micAdaptive)
              Text(
                'Ortam gürültüsü: ${voice.noiseFloorDb.round()} dB, konuşma eşiği: ${voice.effectiveThresholdDb.round()} dB',
                style: const TextStyle(color: Colors.black54, fontSize: 13),
              )
            else ...[
              LabeledSlider(
                label: 'Mikrofon eşiği',
                value: c.micThresholdDb,
                min: -50,
                max: -10,
                divisions: 40,
                format: (v) => '${v.round()} dB',
                onChanged: (v) {
                  c.micThresholdDb = v;
                  profiles.touch();
                },
              ),
              const Text(
                'Gürültülü koridorda eşiği yükseltin (örn. -22). Robot uzaktaki sesleri de alıyorsa yükseltin, '
                'yakından konuşulduğunda bile duymuyorsa düşürün.',
                style: TextStyle(color: Colors.black54, fontSize: 13),
              ),
            ],
            LabeledSlider(
              label: 'Susunca bekleme',
              value: c.silenceMs.toDouble(),
              min: 600,
              max: 4000,
              divisions: 34,
              format: (v) => '${(v / 1000).toStringAsFixed(1)} sn',
              onChanged: (v) {
                c.silenceMs = v.round();
                profiles.touch();
              },
            ),
            const Text(
              'Çocuklar cümle arasında duraksıyorsa bu süreyi uzatın; robot sözü kesmeden bekler.',
              style: TextStyle(color: Colors.black54, fontSize: 13),
            ),
            LabeledSlider(
              label: 'En uzun dinleme',
              value: c.maxListenSec.toDouble(),
              min: 8,
              max: 60,
              divisions: 52,
              format: (v) => '${v.round()} sn',
              onChanged: (v) {
                c.maxListenSec = v.round();
                profiles.touch();
              },
            ),
            if (p.feature('smartListening')) ...[
              LabeledSlider(
                label: 'Bir cümlenin en uzun süresi',
                value: c.maxUtteranceSec.toDouble(),
                min: 5,
                max: 30,
                divisions: 25,
                format: (v) => '${v.round()} sn',
                onChanged: (v) {
                  c.maxUtteranceSec = v.round();
                  profiles.touch();
                },
              ),
              const Text(
                'Akıllı dinleme açık: robot konuşmanın başladığı ve bittiği yeri kendisi bulur, aradaki gürültüyü '
                'atar. Konuşma bu süreyi aşarsa (arkada hiç susmayan bir ses varsa) dinlemeyi bitirip cevap verir.',
                style: TextStyle(color: Colors.black54, fontSize: 13),
              ),
            ],
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Cihazın gürültü bastırması'),
              subtitle: const Text(
                  'Çok gürültülü yerlerde deneyin. Ses tanıma çoğu zaman bu kapalıyken daha iyi çalışır; '
                  'bazı tabletlerde sesi boğar.'),
              value: c.noiseSuppress,
              onChanged: (v) {
                c.noiseSuppress = v;
                profiles.touch();
              },
            ),
            const SizedBox(height: 6),
            Row(children: [
              const Text('Şu anki mikrofon seviyesi:  '),
              Expanded(child: LinearProgressIndicator(value: voice.micLevel.clamp(0.0, 1.0))),
            ]),
            const SizedBox(height: 12),
            LabeledSlider(
              label: 'Eşleşme hassasiyeti',
              value: c.matchThreshold,
              min: 0.5,
              max: 0.95,
              divisions: 45,
              format: (v) => '%${(v * 100).round()}',
              onChanged: (v) {
                c.matchThreshold = v;
                profiles.touch();
              },
            ),
            const Text(
              'Düşük değer: yanlış duyulan cümleleri de tanır ama bazen yanlış cevap verir. Yüksek değer: daha seçici.',
              style: TextStyle(color: Colors.black54, fontSize: 13),
            ),
            if (p.feature('didYouMean')) ...[
              const SizedBox(height: 12),
              const Text(
                'Robot soruyu tam çıkaramayınca soru bankasındaki en yakın soruyu sorar; çocuk "evet" derse cevabı verir. '
                '{soru} yerine o soru gelir.',
                style: TextStyle(color: Colors.black54, fontSize: 13),
              ),
              LinesField(label: '"Bunu mu demek istedin?" cümleleri', lines: c.didYouMeanPhrases, onChanged: (l) {
                c.didYouMeanPhrases = l;
                profiles.touch();
              }),
              LinesField(label: '"Hayır" denince söylenecekler', lines: c.didYouMeanNoReplies, onChanged: (l) {
                c.didYouMeanNoReplies = l;
                profiles.touch();
              }),
            ],
          ],
        ),
        SectionCard(title: 'Ses düzeyleri', icon: Icons.volume_up, children: [
          LabeledSlider(
            label: 'Konuşma sesi',
            value: c.speechVolume,
            min: 0.1,
            max: 1,
            format: (v) => '%${(v * 100).round()}',
            onChanged: (v) {
              c.speechVolume = v;
              profiles.touch();
            },
          ),
          LabeledSlider(
            label: 'Müzik sesi',
            value: c.musicVolume,
            min: 0.1,
            max: 1,
            format: (v) => '%${(v * 100).round()}',
            onChanged: (v) {
              c.musicVolume = v;
              profiles.touch();
            },
          ),
          LabeledSlider(
            label: 'Konuşma hızı',
            value: voice.ttsSpeed,
            min: 0.6,
            max: 1.6,
            divisions: 20,
            format: (v) => '${v.toStringAsFixed(1)}x',
            onChanged: (v) {
              voice.ttsSpeed = v;
              context.read<StorageService>().setTtsSpeed(v);
            },
          ),
          LabeledSlider(
            label: 'Ses inceliği (perde)',
            value: c.voicePitch,
            min: 0.8,
            max: 1.3,
            divisions: 25,
            format: (v) => v < 0.97 ? 'kalın ×${v.toStringAsFixed(2)}' : (v > 1.03 ? 'ince ×${v.toStringAsFixed(2)}' : 'doğal'),
            onChanged: (v) {
              c.voicePitch = v;
              profiles.touch();
            },
          ),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            onPressed: () => voice.speak(profiles.fill('Merhaba! Ben {ad}. Sesim böyle çıkıyor.')),
            icon: const Icon(Icons.play_arrow),
            label: const Text('Sesi dene'),
          ),
        ]),
        const SizedBox(height: 30),
      ],
    );
  }
}
