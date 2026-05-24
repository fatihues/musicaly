# Musicaly Backend Yayina Alma

Bu backend statik hostingde calismaz. `index.html` gibi dosya olarak siteye atilamaz; Node.js calistiran bir sunucu gerekir.

## Mantik

Uygulama su adrese baglanir:

```text
https://api.fatihuesmedia.com.tr
```

Backend bu adreste calisir:

```text
GET /health
GET /resolve/:videoId
GET /stream/:videoId
```

## Plesk/IIS yayini

`backend/audio-resolver` klasoru `api.fatihuesmedia.com.tr` alan adinin web kokune yuklenir. `web.config`, gelen istekleri Node uygulamasina aktarir.

Bagimlilikleri kur:

```bash
npm install
```

Kontrol:

```bash
curl https://api.fatihuesmedia.com.tr/health
```

`/health` cevabinda `cache: "sqlite"`, `cacheSize` ve `cacheTotal` gorunur. SQLite cache dosyasi varsayilan olarak `data/cache.sqlite` altinda olusur. Plesk'te bu klasorun yazilabilir oldugundan emin ol.

Yayinda HTTPS kullan. Uygulama release build'i icin:

```bash
flutter build apk --release --dart-define=MUSICALY_AUDIO_API_BASE=https://api.fatihuesmedia.com.tr
```

Bu build telefonlarda dogrudan yayindaki API'ye baglanir.
