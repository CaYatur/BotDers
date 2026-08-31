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

## 🌟 Öne Çıkan Özellikler

### 🎙️ 1. Tamamen Çevrimdışı Türkçe Ses Tanıma (STT)
- **Model Desteği:** [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) motoru üzerinde optimize edilmiş **OpenAI Whisper** ONNX modelleri (`Whisper Tiny`, `Whisper Base`, `Whisper Small`).
- **Gizlilik ve Hız:** Ses verileri hiçbir sunucuya iletilmez, tamamen cihaz üzerinde işlenir.
- **Akıllı Gürültü ve Sessizlik Filtresi:** Ortam seslerini süzer, konuşma bitiminde otomatik algılama ve işlem yapar.

### 🔊 2. Doğal Türkçe Ses Sentezi (TTS)
- **Piper VITS Modelleri:** Yüksek kaliteli Türkçe ses modelleri (`DFKI Medium`, `Fettah Medium`, `Fahrettin Medium`).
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
- Şifre korumalı güvenli yönetici paneli (Varsayılan şifre: `1234`).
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

---

## 📄 Lisans & Atıflar

Bu proje [MIT Lisansı](LICENSE) altında sunulmaktadır.

### Üçüncü Taraf Kütüphaneler & Modeller
- [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) - Apache 2.0 Lisansı
- [Piper VITS](https://github.com/rhasspy/piper) - MIT Lisansı
- [OpenAI Whisper](https://github.com/openai/whisper) - MIT Lisansı
- [Flutter](https://flutter.dev) - BSD 3-Clause Lisansı

---

<p align="center">
  Geliştirici: <b><a href="https://github.com/CaYatur">CaYatur</a></b>
</p>
