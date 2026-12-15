# Android APK'yı hep aynı anahtarla imzalamak

Android bir uygulamayı ancak aynı anahtarla imzalanmış yeni sürümle güncelleyebilir. GitHub'daki derleme işi
anahtar verilmezse her seferinde yeni bir hata ayıklama anahtarı kullanır; bu yüzden her güncellemede eski
uygulamayı kaldırmak gerekir. Aşağıdaki adımlar bir kez yapılınca sonraki bütün sürümler eskisinin üstüne kurulur.

> Anahtar dosyası ve şifreleri kimseyle paylaşmayın, depoya eklemeyin, sohbete yazmayın. Kaybolursa aynı
> uygulamayı bir daha güncelleyemezsiniz; dosyayı ve şifreleri güvenli iki yerde (ör. şifre yöneticisi ve
> şifreli bir yedek) saklayın.

## 1. Anahtarı oluşturun (Windows, PowerShell)

`keytool` Java ile gelir. Android Studio kuruluysa şu yoldadır:
`C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe`

```powershell
& "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" -genkeypair -v `
  -keystore "$env:USERPROFILE\botders-upload.jks" -storetype PKCS12 `
  -keyalg RSA -keysize 2048 -validity 10000 -alias botders
```

Sizden bir şifre (iki kez) ve ad-soyad gibi bilgiler ister; bilgileri boş geçebilirsiniz, sonda "yes" yazın.
Bu biçimde anahtar şifresi ile depo şifresi aynıdır.

## 2. Dosyayı base64 metne çevirin

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("$env:USERPROFILE\botders-upload.jks")) | Set-Clipboard
```

Metin panoya kopyalanır.

## 3. GitHub'a gizli değer olarak ekleyin

Depo → Settings → Secrets and variables → Actions → New repository secret:

| Ad | Değer |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | 2. adımda kopyalanan metin |
| `ANDROID_KEYSTORE_PASSWORD` | 1. adımda verdiğiniz şifre |
| `ANDROID_KEY_ALIAS` | `botders` |
| `ANDROID_KEY_PASSWORD` | aynı şifre |

## 4. Sonraki derleme

Bir sonraki "Sürüm paketlerini derle" çalıştırmasında günlükte "APK kayıtlı anahtarla imzalanacak" ve
sertifikanın SHA-256 parmak izi görünür. Bu anahtarla imzalanan ilk sürüm için tabletlerde bir kez daha eski
uygulamayı kaldırmak gerekir (profili Yönetim → Robot → Profil'den dışa aktarıp sonra içe aktarın). Sonraki
sürümler doğrudan eskisinin üstüne kurulur, veriler kalır.

Bilgisayarda `flutter build apk --release` ile aynı imzayı almak isterseniz `android/key.properties` dosyası
oluşturun (depoya eklenmez):

```
storeFile=C:\\Users\\<kullanıcı>\\botders-upload.jks
storePassword=...
keyAlias=botders
keyPassword=...
```
