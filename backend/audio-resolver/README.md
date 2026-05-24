# Musicaly Audio Resolver

Musicaly icin kucuk backend resolver ve stream proxy servisidir.

## Sunucu

Bu servis yayindaki API icin kullanilir:

```text
https://api.fatihuesmedia.com.tr
```

Sunucuda `yt-dlp` varsa en hizli ve saglam cozum icin yolunu ver:

```bash
YT_DLP_PATH=/usr/local/bin/yt-dlp PORT=8787 npm start
```

`YT_DLP_PATH` verilmezse servis Piped ve Invidious instance havuzuna duser.

## Kalici cache

Resolve edilen audio URL'leri SQLite'a yazilir. Varsayilan dosya:

```text
data/cache.sqlite
```

Ortam degiskenleri:

```bash
CACHE_DB_PATH=/path/to/cache.sqlite
CACHE_TTL_MS=21600000
CACHE_REFRESH_INTERVAL_MS=3600000
CACHE_REFRESH_MAX_ITEMS=50
CACHE_REFRESH_RECENT_WINDOW_MS=86400000
```

Saatlik refresh job son 24 saatte kullanilan kayitlardan en fazla 50 tanesini yeniler.

## Flutter baglantisi

Debug veya release build alirken yayindaki API adresini ver:

```bash
flutter build apk --release --dart-define=MUSICALY_AUDIO_API_BASE=https://api.fatihuesmedia.com.tr
```

Bu build ile uygulama guncelleme manifestini varsayilan olarak
`https://api.fatihuesmedia.com.tr/app-update` adresinden kontrol eder.

## Endpointler

- `GET /health`
- `GET /app-update`
- `GET /resolve/:videoId`
- `GET /stream/:videoId`

`/stream/:videoId`, ExoPlayer Range isteklerini destekler. Direkt URL cache'i SQLite'ta kalici tutulur; servis yeniden baslasa bile gecerli kayitlar korunur.

## APK guncelleme ortam degiskenleri

```bash
APP_UPDATE_ENABLED=true
APP_UPDATE_VERSION_CODE=2
APP_UPDATE_VERSION_NAME=1.0.1
APP_UPDATE_APK_URL=https://site-adresiniz.com/musicaly.apk
APP_UPDATE_APK_SIZE_BYTES=57855291
APP_UPDATE_SHA256=bc55d501da049d273452dd4e2f099361f6144b91784a4fc30aeac1a1ae6c6384
APP_UPDATE_RELEASE_NOTES="Yeni ozellikler ve hata duzeltmeleri."
APP_UPDATE_MANDATORY=false
APP_UPDATE_MIN_SUPPORTED_VERSION_CODE=0
```
