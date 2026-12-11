/*
  BotDers / İZCAN - Kapı hareket sensörü (ESP32 + PIR)

  Ne yapar?
    Kapıdan biri geçince tablete "biri geldi" haberi gönderir; robot da
    "Hoş geldin" ya da "Güle güle" der. Görüntü veya ses göndermez, sadece
    "sensör a tetiklendi" bilgisini yollar.

  Gerekenler
    - ESP32 geliştirme kartı (ör. ESP32 DevKit)
    - 1 ya da 2 adet HC-SR501 PIR hareket sensörü
    - Arduino IDE + "esp32" kart paketi (Espressif)

  Bağlantı (her sensör için)
    PIR VCC -> ESP32 5V (VIN)
    PIR GND -> ESP32 GND
    PIR OUT -> SENSOR_A_PIN (ikinci sensör varsa SENSOR_B_PIN)

  İki sensörle yön algılama
    Uygulamada "Gelen-Giden Selamlama > Kapı sensörü" bölümünde modu
    "İki sensör (yönü anlar)" yapın. Sensör A kapının dış tarafına,
    sensör B iç tarafına bakmalı. Önce A sonra B tetiklenirse "geldi",
    önce B sonra A tetiklenirse "gitti" sayılır. Ters çalışırsa uygulamadaki
    "Yönü ters çevir" anahtarını açın.

  Kurulum
    1) Uygulamada Yönetim > Gelen-Giden Selamlama ekranını açın, kapı
       sensörünü açın ve "Sensör adresi" satırını kopyalayın. Örnek:
         http://192.168.1.50:8080/api/presence?key=AbCd1234&sensor=a
    2) Aşağıdaki WIFI_*, ROBOT_HOST, ROBOT_PORT ve SENSOR_KEY değerlerini
       o adrese göre doldurun.
    3) Tabletin IP adresi değişmesin diye okul modeminde tablete sabit IP
       (DHCP rezervasyonu) verin.
    4) Kartı yükleyin, Seri Monitör'ü 115200 hızında açıp deneyin.
*/

#include <WiFi.h>
#include <HTTPClient.h>

// ---------------- Ayarlar ----------------
const char* WIFI_SSID     = "OKUL_WIFI_ADI";
const char* WIFI_PASSWORD = "WIFI_SIFRESI";

const char* ROBOT_HOST = "192.168.1.50";  // tabletin IP adresi
const int   ROBOT_PORT = 8080;            // uygulamadaki uzaktan panel portu
const char* SENSOR_KEY = "BURAYA_SENSOR_ANAHTARI";  // uygulamadaki key= değeri

const int  SENSOR_A_PIN = 27;
const int  SENSOR_B_PIN = 26;
const bool USE_SENSOR_B = false;  // iki sensör varsa true yapın

// Aynı sensör bu kadar süre içinde tekrar haber vermez (milisaniye).
const unsigned long REPEAT_GUARD_MS = 3000;
// ------------------------------------------

unsigned long lastSentA = 0;
unsigned long lastSentB = 0;
int lastStateA = LOW;
int lastStateB = LOW;

void connectWifi() {
  if (WiFi.status() == WL_CONNECTED) return;
  Serial.print("Wi-Fi'ye bağlanılıyor");
  WiFi.mode(WIFI_STA);
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
  unsigned long start = millis();
  while (WiFi.status() != WL_CONNECTED && millis() - start < 20000) {
    delay(500);
    Serial.print(".");
  }
  Serial.println();
  if (WiFi.status() == WL_CONNECTED) {
    Serial.print("Bağlandı, IP: ");
    Serial.println(WiFi.localIP());
  } else {
    Serial.println("Bağlanamadı, biraz sonra tekrar denenecek.");
  }
}

void sendEvent(const char* sensor) {
  connectWifi();
  if (WiFi.status() != WL_CONNECTED) return;

  HTTPClient http;
  String url = String("http://") + ROBOT_HOST + ":" + ROBOT_PORT +
               "/api/presence?key=" + SENSOR_KEY + "&sensor=" + sensor;
  http.setTimeout(3000);
  http.begin(url);
  int code = http.GET();
  String body = code > 0 ? http.getString() : String("");
  http.end();

  Serial.printf("Sensör %s -> HTTP %d %s\n", sensor, code, body.c_str());
  if (code == 404 || code == 401) {
    Serial.println("Anahtar yanlış ya da uygulamada kapı sensörü kapalı.");
  }
}

void setup() {
  Serial.begin(115200);
  pinMode(SENSOR_A_PIN, INPUT);
  if (USE_SENSOR_B) pinMode(SENSOR_B_PIN, INPUT);
  connectWifi();
  // PIR sensörleri açıldıktan sonra yaklaşık 30-60 saniye kendini ayarlar.
  Serial.println("Sensörler ısınıyor (30 sn)...");
  delay(30000);
  Serial.println("Hazır.");
}

void loop() {
  unsigned long now = millis();

  int a = digitalRead(SENSOR_A_PIN);
  if (a == HIGH && lastStateA == LOW && now - lastSentA > REPEAT_GUARD_MS) {
    lastSentA = now;
    sendEvent("a");
  }
  lastStateA = a;

  if (USE_SENSOR_B) {
    int b = digitalRead(SENSOR_B_PIN);
    if (b == HIGH && lastStateB == LOW && now - lastSentB > REPEAT_GUARD_MS) {
      lastSentB = now;
      sendEvent("b");
    }
    lastStateB = b;
  }

  delay(50);
}
