# Musicaly

Musicaly; reklamsiz, aboneliksiz ve sade bir muzik dinleme deneyimi icin hazirlanan Flutter uygulamasidir.

## Gelistirme

```powershell
flutter pub get
flutter test
flutter run
```

## Android yayin hazirligi

1. `android/key.properties.example` dosyasini `android/key.properties` olarak kopyala.
2. Gercek upload keystore bilgilerini `android/key.properties` icine yaz.
3. Keystore dosyasini `android/upload-keystore.jks` konumuna koy ya da `storeFile` yolunu guncelle.
4. Play Console icin paket uret:

```powershell
flutter build appbundle --release
```

Yayin dosyasi `build/app/outputs/bundle/release/app-release.aab` altinda olusur.

## APK guncelleme sistemi

Play Store kullanmadan APK dagitimi icin uygulama acilista bir guncelleme
manifesti kontrol eder. Manifest adresini build sirasinda ver:

```powershell
flutter build apk --release --dart-define=MUSICALY_UPDATE_MANIFEST_URL=https://site-adresiniz.com/update.json
```

Eger `MUSICALY_AUDIO_API_BASE` verildiyse ve ayrica manifest adresi verilmediyse
uygulama otomatik olarak `${MUSICALY_AUDIO_API_BASE}/app-update` adresini kullanir.

Manifest ornegi `promo/update.json` dosyasinda. Yeni APK yayinlarken:

- `pubspec.yaml` icindeki build numarasini arttir: `version: 1.0.1+2`
- Yeni APK'yi ayni package name ve ayni keystore ile imzala.
- APK'yi sunucuya yukle.
- `update.json` icindeki `versionCode`, `versionName`, `apkUrl`, `apkSizeBytes`
  ve mumkunse `sha256` degerlerini guncelle.

## Kontrol listesi

- Paket adi: `com.musicaly.app.musicaly`
- Uygulama adi: `Musicaly`
- Ikon ve acilis gorseli Musicaly markasina gore ayarlandi.
- Release imzasi `android/key.properties` varsa otomatik kullanilir.
- Gizli anahtar dosyalari `.gitignore` ile disarida tutulur.
