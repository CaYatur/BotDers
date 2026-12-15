# 🤖 BotDers - Akıllı & Sesli Ders Programı Asistanı

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-3.24-02569B?logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Dart-3.5-0175C2?logo=dart&logoColor=white" alt="Dart" />
  <img src="https://img.shields.io/badge/Platform-Windows%20%7C%20macOS%20%7C%20Linux%20%7C%20Android%20%7C%20iOS%20%7C%20Web-4285F4" alt="Platform" />
  <img src="https://img.shields.io/badge/License-MIT-green.svg" alt="License: MIT" />
  <img src="https://img.shields.io/badge/Offline_AI-Sherpa--ONNX-FF6F00" alt="Offline AI" />
</p>

---

**BotDers**, okullar, sınıflar ve öğrenciler için geliştirilmiş **tamamen çevrimdışı (offline)** çalışan yapay zeka destekli, sesli ve animasyonlu interaktif ders programı asistanıdır.

> [!NOTE]
> **Yapay Zeka Mimarisi:** BotDers, yapay zeka olarak bir dil modeli (LLM) **içermez**. Yapay zeka yetenekleri tamamen cihaz üzerinde çalışan yerel ses işleme modellerinden (**OpenAI Whisper STT** ve **Piper VITS TTS**) oluşur. Diyalog ve ders programı sorguları deterministik, hızlı ve güvenli yerel kural motoru ile gerçekleştirilir.

Cihaz üzerinde yerel olarak koşan konuşma tanıma (STT) ve Türkçe ses sentezleme (TTS) modelleri sayesinde internet bağlantısına ihtiyaç duymadan öğrenci isimlerini anlar, ders programlarını sorgular, sıradaki dersleri bildirir ve eğlenceli sohbetler gerçekleştirir.

---

## 🦾 Robot Modu (Tablet Yüzü) — Yeni

BotDers artık bir robotun gövdesindeki tablete takılıp **robotun yüzü** olarak çalışabilir. Varsayılan görünüm tam ekran, ayarlanabilir bir robot yüzüdür; eski maskotlar ve klasik ekran ayarlardan seçilebilir. Uygulama geneldir: bir robota ait isim, cümleler, anonslar ve şarkılar tek bir **profil dosyası** ile içeri aktarılır.

### Robot yüzü
- Tam ekran yüz, 12 duygu: normal, mutlu, kahkaha, sevgi, üzgün, uykulu, şaşkın, düşünen, müzik, göz kırpma, dinliyor, kafası karışık.
- Konuşurken ağız sese göre oynar; dinlerken mikrofon seviyesi altta görünür; gözler kırpar ve etrafa bakar.
- **Yönetim → Robot → Yüz Tasarımı** ekranında canlı önizleme ile her şey değişir: arka plan renkleri, göz şekli/boyutu/aralığı, göz bebeği, parıltı, kaşlar, yanaklar, 7 ağız stili, ışıma, tarama çizgileri ve hazır yüzler.
- **Arka plan:** geçişli, ortadan yayılan, düz renk, renkli ışıklar veya **kendi resminiz** (karartma ayarıyla). Kenar karartma, LED ekran çizgileri, müzik çalarken renkli ışıklar.
- **Hareketli süsler:** yıldız, baloncuk, kar, kalp, konfeti, parıltı; rengi, miktarı ve hızı ayarlanır.
- **Aksesuarlar:** anten, fiyonk, gözlük, kulaklık, parti şapkası, taç, mezuniyet kepi. Özel günlerde ve doğum günlerinde isteğe bağlı parti şapkası ve konfeti.
- **Yerleşim ve çerçeve:** yüzü büyütüp küçültme, sağa-sola ve yukarı-aşağı kaydırma (robot gövdesindeki ekran boşluğuna oturtmak için), ters çevirme, ekran kenarı çerçevesi.
- **Gece görünümü:** belirlenen saatlerde koyu renkler ve kısık ışıma.
- **Duygular:** ifade gücü (sakin ↔ abartılı), duyguya göre göz rengi (her duygu için renk seçilebilir), göz çevresi çizgisi.

### Etkileşim ve ekran
**Yönetim → Robot → Etkileşim ve Ekran**
- Tek dokunuş, çift dokunuş ve basılı tutmaya ayrı eylem atanır: dinle, dokunma tepkisi, selam ver, şaka, bilgi, yarışma, bilmece, sayı tahmini, saati söyle, şarkı, panoyu oku.
- Robot dokunulan yere bakar; ön kamera açıksa önündeki kişiye bakar (yön tersse ayardan çevrilir). Boştayken ara sıra göz kırpar, gülümser, düşünür.
- Saatin yeri, boyu ve tarih; altyazının yeri, boyu, rengi ve arka şeridi.
- **Ekran panosu:** robot konuşmuyorken altta sırayla duyuru yazıları; istenirse boştayken sesli de okur.
- **Gürültü uyarısı:** sınıf uzun süre çok gürültülüyse nazikçe uyarır. Mikrofon yalnızca robot dinlerken ölçer, bu yüzden "Sürekli dinleme" açık olmalıdır. Ses kaydedilmez.

### Oyunlar ve eğlence
**Yönetim → Robot → Oyunlar**: bilgi yarışması, bilmeceler, kendiliğinden üretilen matematik soruları ve **sayı tahmin oyunu** ("sayı tut", robot "daha büyük / daha küçük" der). Sorular düzenlenebilir; hazır 20 soru gelir. "Bana bir bilgi söyle" ile günün bilgisi, "5 dakika sayaç kur" ile ekranda geri sayım, soru-cevapta **geri sayım** eylemiyle "karneye kaç gün kaldı" gibi sorular.

### Özel günler, tatiller ve doğum günleri
- **Özel günler:** 23 Nisan, 29 Ekim, Öğretmenler Günü gibi günlerde selamda veya belirli saatte mesaj. Tatil günlerinde duyuru yapılmaz.
- **Doğum günleri:** ad ve gün girilir; robot o gün ilk selamda ya da seçilen saatte kutlar (aynı gün birden fazla kişi varsa birlikte).

### Gelen-giden selamlama (ön kamera ve kapı sensörü)
- **Ön kamera:** tabletin ön kamerası yüz görünce selam verir. Sabah aralığında "Hoş geldin", akşam aralığında "Güle güle" der; saat aralıkları ve cümleler düzenlenir. **Görüntü kaydedilmez ve hiçbir yere gönderilmez**; yüz algılama cihazın içinde yapılır. Robot konuşurken veya uykudayken kamera durur. Kamera tablete göre ters algılıyorsa ayardan döndürme seçilir.
- **Kapı sensörü (isteğe bağlı):** ESP32 ve PIR sensörüyle kapıdan geçenleri algılar. İki sensörle geliş-gidiş yönünü anlar. Örnek kod: [`docs/esp32_pir_sensor.ino`](docs/esp32_pir_sensor.ino). Sensör adresi ve anahtarı Gelen-Giden Selamlama ekranında yazar. Sensör, yönetim şifresini bilmez; yalnızca kendi anahtarıyla haber verir. Uzaktan panel kapalıyken de sensör adresi çalışır.

### Ders saatlerinden duyuru
Ders programındaki derslerin başlangıcından birkaç dakika önce otomatik "derse geçelim" duyurusu (istenirse şarkıyla) ve teneffüs duyurusu üretir. Belirli sınıflar seçilebilir. Elle yazılan duyurularla birlikte çalışır.

### İstatistik ve öğrenme
Bugün ve son 7 günde kaç kez selam verildiği, kaç soru sorulduğu, en çok sorulan sorular ve **robotun anlayamadığı sorular**. Anlayamadığı bir soruya dokunup cevap yazarak soru-cevap bankasına eklenir.

### Açılıp kapatılabilen özellikler
**Yönetim → Robot → Özellikler**: ders programı soruları, soru-cevap, sürekli dinleme, isimle uyandırma ("İzcan …"), anlamayınca cevap verme, zamanlı duyurular, müzik, açılış selamı, boşta kendiliğinden konuşma, mesai dışı uyku, altyazı, dokununca dinleme, saat, uzaktan yönetim paneli.

### Zamanlı duyurular
Saat, günler, metin, tekrar sayısı, tekrarlar arası bekleme ve isteğe bağlı şarkı ayarlanır (sadece konuşma / sadece şarkı / ikisi). Birden fazla saate aynı anonsu tek seferde eklemek ve "Şimdi dene" ile denemek mümkündür. Metinlerde `{ad}`, `{saat}`, `{gün}`, `{tarih}`, `{selam}` kullanılabilir.

### Müzik
**Yönetim → Robot → Müzik** ekranından şarkı dosyası yüklenir. Şarkı çalarken robot dinlemeyi durdurur. Çocuklar "şarkı söyle" dediğinde veya bir anonsa bağlandığında çalar; yüze dokununca durur.

### Soru-cevap bankası
Sorular birebir yazılmak zorunda değildir: Türkçe harf farkları, ek değişiklikleri ve küçük ses tanıma hataları tolere edilir. Her kayda birden fazla soru ve cevap (rastgele seçilir), yüz ifadesi ve eylem (saat/tarih/gün söyle, şaka, şarkı çal, müziği durdur, uyu, uyan) bağlanabilir. Ekrandaki test kutusu, yazılan cümlenin hangi kayda ne puanla eşleştiğini gösterir.

### Profil içe / dışa aktarma
**Yönetim → Robot → Profil**: tüm robot ayarları tek `.json` dosyası, şarkılarla ve arka plan resmiyle birlikte `.zip` olarak dışa aktarılır; başka bir tablete içe aktarılır. İstenirse okul verileri (sınıf, öğrenci, ders programı) de dahil edilir veya içe aktarırken mevcut okul verisi korunur.

**İZCAN profili:** `profiles/izcan_profil.json` dosyasını içe aktarın, sonra Müzik ekranından "İz Akademi Şarkısı" kaydına şarkı dosyasını yükleyin. Bu profilde ön kamerayla gelen-giden selamlaması açıktır; tablet ilk seferde kamera izni sorar.

### Tablet / kiosk
- Yatay ekran kilidi, tam ekran (sistem çubukları gizli), ekran hep açık, uykuda ekranı karartma.
- Mesai saatleri: dışında robot uyur (ekran kararır); yüze dokununca birkaç dakikalığına uyanır. "Uyu" denince de uyur, dokununca uyanır.
- Android: uygulamaya sabitleme (çocuklar çıkamaz) ve "ana ekran uygulaması yap" (tablet açılınca robot yüzü gelir).
- **Gizli köşeler:** sol üst köşeye 3 saniye basılı tutun → yönetim paneli; sağ üst köşeye basılı tutun → yazarak konuşma kutusu.

### Uzaktan yönetim paneli (yerel ağ)
Aynı Wi‑Fi'daki bir telefon veya bilgisayardan tarayıcıyla açılır (adres Kiosk ekranında yazar, varsayılan port 8080). Robota söyletme, soru sorma, şarkı çalma/durdurma, yüz ifadesi, uyutma, anonsu hemen çalma, oyun başlatma, sayaç kurma, özellikleri açıp kapatma, istatistik ve anlaşılamayan sorulara cevap ekleme, profili düzenleme, içe/dışa aktarma ve şarkı yükleme yapılabilir. Yönetici şifresi ile korunur; **şifre 1234 iken panel açılmaz**, önce şifreyi değiştirin.

### Sürüm paketleri (GitHub Actions)
**Actions → "Sürüm paketlerini derle" → Run workflow** ile sürüm numarası girilir (ör. `1.0.1`). Android APK ve Windows x64 zip derlenir, `docs/release-notes/v<sürüm>.md` notlarıyla **taslak** sürüm oluşturulur; Releases sayfasından gözden geçirip yayınlarsınız. Tabletlerin eski sürümün üstüne güncellenebilmesi için APK'nın hep aynı anahtarla imzalanması gerekir: imza anahtarını depo ayarlarında `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` gizli bilgileri olarak ekleyin (ayrıntı iş dosyasının başında).

---

## 🌟 Öne Çıkan Özellikler

### 🎙️ 1. Tamamen Çevrimdışı Türkçe Ses Tanıma (STT)
- **Model Desteği:** [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) motoru üzerinde optimize edilmiş **OpenAI Whisper** ONNX modelleri (`Whisper Tiny`, `Whisper Base`, `Whisper Small`).
- **Gizlilik ve Hız:** Ses verileri hiçbir sunucuya iletilmez, tamamen cihaz üzerinde işlenir.
- **Akıllı Gürültü ve Sessizlik Filtresi:** Ortam seslerini süzer, konuşma bitiminde otomatik algılama ve işlem yapar.
- **Akıllı dinleme:** [Silero VAD](https://github.com/snakers4/silero-vad) konuşmanın başını ve sonunu bulur; Whisper'a yalnızca konuşulan kısım gider.
- **Cihaza göre hız testi:** Model ilk açıldığında bir cümle tanıtılıp süre ölçülür; tablet yavaşsa bir alt modele geçilir. Ayarlar → Dinleme ve Hız.
- **"Bunu mu demek istedin?":** Soru tam çıkarılamayınca en yakın soru sorulur, çocuk "evet" derse cevap verilir.

### 🔊 2. Doğal Türkçe Ses Sentezi (TTS)
- **Piper VITS Modelleri:** Yüksek kaliteli Türkçe ses modelleri (`DFKI Medium`, `Fettah Medium`, `İlkız Medium`, `Fahrettin Medium`).
- **Kokoro (Türkçe):** `Kokoro Emre` (erkek) ve `Kokoro Elif` (kadın) sesleri; aynı modeli paylaşırlar. Model: [empiriolabsai/kokoro-turkish](https://huggingface.co/empiriolabsai/kokoro-turkish) (Apache-2.0).
- **Uygulamanın kendi onnxruntime motoruyla çalışan sesler** (sherpa-onnx'in içindeki onnxruntime kullanılır, ek kütüphane gerekmez):
  - `Okur` (erkek): [ahakan/okur-tts](https://huggingface.co/ahakan/okur-tts), Ahmet Hakan Beşel, CC BY 4.0.
  - `EMA Lightning` (kadın): [canberkkkkkk/ema-lightning](https://huggingface.co/canberkkkkkk/ema-lightning), Canberk Aslan, Apache-2.0.
  - `Ahenk Cep`, `Ahenk Cep Neşeli`, `Ahenk Cep Sakin` (kadın): [ozgurguler/ahenk-cep-tr](https://huggingface.co/ozgurguler/ahenk-cep-tr), Özgür Güler, CC BY 4.0.
  - `Tiny-Voca Kadın` ve `Tiny-Voca Erkek`: [oddadmix/tiny-voca-turkish](https://huggingface.co/oddadmix/tiny-voca-turkish), Apache-2.0 (tiny-voca mimarisi: Muhammed Nazeem). Modelin eSpeak ön ucu yerine uygulamada kural tabanlı Türkçe okuma kullanılır.
- **Robotik Ses Efekti:** Dijital ring modulation ve bit-crush algoritmaları ile özel robotik ses modu.
- **Hız ve Ton Kontrolü:** Konuşma hızını 0.5x - 2.0x arasında ayarlayabilme.

### 🤖 3. İnteraktif ve Özelleştirilebilir Maskotlar
- Özel vektörel çizimlerle tasarlanmış 4 farklı maskot:
  - 🤖 **Robot:** Tam vücut veya Sadece Kafa görünümü.
  - 🐱 **Kedi (Cat):** Sevimli göz kırpma ve kulak titreşimleri.
  - 🦉 **Baykuş (Owl):** Bilge bakışlar ve animasyonlar.
  - 👽 **Uzaylı (Alien):** Fütüristik anten ve göz detayları.
- **Dinamik Animasyonlar:**
  - Bekleme durumunda süzülme (idle floating) ve rastgele göz kırpma (blinking).
  - Konuşurken senkronize ağız hareketleri (lip-sync).
  - Dinleme modunda parlayan anten ve göstergeler.
  - Farklı boyut seçenekleri (Küçük, Orta, Büyük, Tam Ekran).

### 📅 4. Kapsamlı Ders ve Sınıf Yönetimi
- **Sınıf & Öğrenci Yönetimi:** Çoklu sınıf tanımlama ve öğrencileri sınıflarla eşleştirme.
- **Haftalık & Günlük Ders Programı:** Sınıflara özel saat saat ders planlaması.
- **Esnek Süre Ayarları:** Ders süresi (varsayılan 40 dk), teneffüs süresi (varsayılan 10 dk), öğle arası zamanı ve süresi.
- **Güne Özel Programlar:** Haftanın her günü için farklı saat aralıkları belirleyebilme.
- **Ders Kategorileri:** Temel Dersler, Yabancı Dil, Sanat ve Spor vb. kategorilendirme.

### 💬 5. Doğal Dil İşleme & Sohbet Motoru
- **Ders Sorguları:**
  - *"Şu an hangi ders var?"* -> Mevcut dersi ve kalan süreyi söyler.
  - *"Sıradaki ders ne?"* -> Sonraki dersi ve başlangıç saatini bildirir.
  - *"Dersler ne zaman bitiyor?"* -> Günün son dersini ve çıkış saatini söyler.
  - *"Pazartesi günü derslerim ne?"* -> Belirtilen günün tam listesini okur.
  - *"Tüm derslerimi söyle"* -> Haftalık ders özetini sunar.
- **Oturum Hafızası:** 15 saniyelik aktif oturum sayesinde öğrenci bir kez adını söylediğinde arka arkaya soru sorabilir.
- **İsim Ayrıştırma (Disambiguation):** Aynı isimde birden fazla öğrenci varsa soyadı sorgulaması yapar.
- **Eğlenceli Sohbet:** Günaydın, iyi günler selamlama, hal hatır sorma, fıkralar ve okul şakaları.

### ⚙️ 6. Yönetici Paneli & Kişiselleştirme
- Şifre korumalı güvenli yönetici paneli (Varsayılan şifre: `1234`; panel ilk açılışta değiştirmenizi önerir).
- Canlı tema seçenekleri (Lacivert, Siyah, Koyu Mavi, Koyu Yeşil, Koyu Kırmızı, Koyu Mor veya Özel Renk Paleti).
- Sohbet balonunun yerleşimi (Üst, Orta, Alt, Gizli, Kompakt) ve metin boyutu.
- Masaüstü için tam ekran (kiosk / akıllı tahta) modu.

---

## 🏗️ Mimari ve Teknolojiler

```mermaid
graph TD
    A[Kullanıcı Arayüzü / UI] --> B[VoiceService]
    A --> C[ChatService]
    A --> D[StorageService - Hive DB]
    
    B --> E[sherpa_onnx STT - Whisper]
    B --> F[sherpa_onnx TTS - Piper VITS]
    B --> G[audioplayers / record]
    
    C --> H[ScheduleService]
    C --> B
    C --> D
    
    H --> D
    
    I[ModelService] --> J[HuggingFace / GitHub Model Downloader & Extractor]
    I --> B
```

### Kullanılan Başlıca Paketler:
| Paket | Açıklama |
| :--- | :--- |
| `sherpa_onnx` | Çevrimdışı STT & TTS Onnx motoru |
| `hive` / `hive_flutter` | Hızlı ve hafif NoSQL yerel veritabanı |
| `provider` | Reaktif durum yönetimi (State Management) |
| `record` & `audioplayers` | Ses kaydı alma ve oynatma |
| `window_manager` | Masaüstü pencere ve tam ekran yönetimi |
| `archive` | Model arşivlerini (.tar.bz2) yerel açma |

---

## 🚀 Kurulum ve Çalıştırma

### Gereksinimler
- [Flutter SDK](https://flutter.dev/docs/get-started/install) (>= 3.24.0)
- [Dart SDK](https://dart.dev/get-dart) (>= 3.5.0)
- **Windows için:** Visual Studio (C++ Desktop Development yüklü)
- **Android için:** Android Studio & Android SDK

### Adımlar

1. **Depoyu klonlayın:**
   ```bash
   git clone https://github.com/CaYatur/BotDers.git
   cd BotDers
   ```

2. **Bağımlılıkları yükleyin:**
   ```bash
   flutter pub get
   ```

3. **Uygulamayı başlatın:**
   ```bash
   # Windows Masaüstü
   flutter run -d windows

   # Chrome Web
   flutter run -d chrome

   # Android Cihaz
   flutter run -d android
   ```

4. **Model Kurulumu:**
   - Uygulama ilk açıldığında `Model Kurulum Ekranı` ile karşılaşacaksınız.
   - **"Modelleri İndir"** butonuna basarak Türkçe TTS ve Whisper STT modellerini tek tıkla cihazınıza indirebilirsiniz (~250 MB).
   - Dilerseniz *"Modelsiz Devam Et"* seçeneği ile yazılı modda çalıştırabilirsiniz.

---

## 🗣️ Örnek Sesli Komutlar

| Soru / Komut | Örnek Yanıt |
| :--- | :--- |
| *"Ben Ahmet"* | *"Ahmet, şu anda Matematik dersin var. Ders 10:10'da bitiyor."* |
| *"Şimdi ne var?"* | *"Sıradaki dersin Fen Bilimleri. 10:20'de başlıyor, 10 dakika kaldı."* |
| *"Dersler ne zaman bitiyor?"* | *"Ahmet, bugün dersler 15:35'te bitiyor. Son ders: Bilişim."* |
| *"Pazartesi hangi dersler var?"* | *"Pazartesi: Türkçe (08:30-09:15), Matematik (09:25-10:10)..."* |
| *"Bana bir şaka yap"* | *"Matematik kitabı neden üzgündür? Çünkü çok fazla problemi vardır!"* |
| *"Tüm derslerimi söyle"* | *Haftalık tüm ders programını sıralar.* |

---

## 📁 Proje Dizin Yapısı

```
BotDers/
├── lib/
│   ├── main.dart                      # Uygulama başlangıcı ve Provider konfigürasyonu
│   ├── models/                        # Hive Veri Modelleri
│   │   ├── app_settings.dart          # Yönetici ayarları
│   │   ├── schedule_entry.dart        # Ders programı kaydı
│   │   ├── school_class.dart          # Sınıf tanımı
│   │   └── student.dart               # Öğrenci tanımı
│   ├── screens/                       # Arayüz Ekranları
│   │   ├── home_screen.dart           # Ana etkileşim ekranı
│   │   ├── model_setup_screen.dart    # Yapay zeka model indirme ekranı
│   │   └── admin/                     # Yönetim Paneli
│   │       ├── admin_login_screen.dart
│   │       ├── admin_panel_screen.dart
│   │       ├── class_management_screen.dart
│   │       ├── student_management_screen.dart
│   │       ├── schedule_management_screen.dart
│   │       ├── subject_management_screen.dart
│   │       ├── lesson_time_settings_screen.dart
│   │       └── settings_screen.dart
│   ├── services/                      # İş Mantığı & Servisler
│   │   ├── chat_service.dart          # Doğal dil işleme & diyalog yönetimi
│   │   ├── model_service.dart         # Model indirme ve dosya yönetimi
│   │   ├── schedule_service.dart      # Ders zamanı ve program hesaplamaları
│   │   ├── storage_service.dart       # Hive veritabanı CRUD işlemleri
│   │   └── voice_service.dart         # STT/TTS ve ses efekt motoru
│   └── widgets/
│       └── mascot_widget.dart         # Animasyonlu vektörel maskotlar
├── test/                              # Test dosyaları
├── pubspec.yaml                       # Paket bağımlılıkları ve ayarlar
├── LICENSE                            # MIT Lisansı
└── README.md                          # Proje dokümantasyonu
```

---

## 🔒 Güvenlik & Gizlilik
- Hiçbir mikrofon kaydı veya kullanıcı verisi internete iletilmez veya buluta kaydedilmez.
- Tüm veritabanı cihazın yerel depolama alanında (`Documents/BotDers`) tutulur.
- Yönetim paneli parola doğrulaması ile korunmaktadır.
- Ön kamera kullanılıyorsa görüntüler yalnızca yüz var mı diye cihazın içinde incelenir; kaydedilmez, gönderilmez. Kamera özelliği varsayılan olarak kapalıdır.

---

## 📄 Lisans & Atıflar

Bu proje [MIT Lisansı](LICENSE) altında sunulmaktadır.

### Üçüncü Taraf Kütüphaneler & Modeller
- [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) - Apache 2.0 Lisansı
- [Piper VITS](https://github.com/rhasspy/piper) - MIT Lisansı
- [EMA Lightning](https://huggingface.co/canberkkkkkk/ema-lightning) (Canberk Aslan) ve [Tiny-Voca Turkish](https://huggingface.co/oddadmix/tiny-voca-turkish) - Apache 2.0 Lisansı
- [Okur](https://huggingface.co/ahakan/okur-tts) (Ahmet Hakan Beşel) ve [Ahenk Cep](https://huggingface.co/ozgurguler/ahenk-cep-tr) (Özgür Güler) - CC BY 4.0 Lisansı
- [OpenAI Whisper](https://github.com/openai/whisper) - MIT Lisansı
- [Silero VAD](https://github.com/snakers4/silero-vad) - MIT Lisansı (`assets/models/silero_vad.onnx`)
- [Flutter](https://flutter.dev) - BSD 3-Clause Lisansı

---

<p align="center">
  Geliştirici: <b><a href="https://github.com/CaYatur">CaYatur</a></b>
</p>
