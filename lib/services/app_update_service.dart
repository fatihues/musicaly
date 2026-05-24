import 'dart:io'; // Platform ve dosya islemleri

import 'package:crypto/crypto.dart'; // APK hash dogrulama
import 'package:dio/dio.dart'; // HTTP ve dosya indirme
import 'package:flutter/services.dart'; // Android method channel
import 'package:path_provider/path_provider.dart'; // Gecici klasor yolu

// APK guncelleme kontrolu, indirme ve kurulum baslatma servisi.
class AppUpdateService {
  AppUpdateService({Dio? dio}) // Testte ozel Dio verilebilir.
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 6), // Baglanti limiti
              receiveTimeout: const Duration(seconds: 20), // Cevap limiti
              sendTimeout: const Duration(seconds: 8), // Gonderim limiti
              responseType: ResponseType.json, // Manifest JSON gelir
              headers: const {
                'Accept': 'application/json', // JSON cevap iste
                'User-Agent': 'Musicaly/1.0', // Sunucu log etiketi
              },
            ),
          );

  final Dio _dio; // HTTP istemcisi

  static const _channel = MethodChannel(
    'com.musicaly.app.musicaly/app_update',
  ); // Android native kanal

  static const String _manifestUrl = String.fromEnvironment(
    'MUSICALY_UPDATE_MANIFEST_URL',
  ); // Direkt manifest adresi

  static const String _backendBase = String.fromEnvironment(
    'MUSICALY_AUDIO_API_BASE',
  ); // Backend varsa /app-update kullanilir

  bool get isConfigured => _resolvedManifestUri != null; // Adres var mi?

  Uri? get _resolvedManifestUri {
    final raw =
        _manifestUrl
            .trim()
            .isNotEmpty // Oncelik direkt manifestte
        ? _manifestUrl.trim()
        : _backendBase
              .trim()
              .isNotEmpty // Yoksa backend endpoint
        ? '${_backendBase.trim().replaceAll(RegExp(r"/+$"), '')}/app-update'
        : '';

    if (raw.isEmpty) return null; // Adres verilmemis
    final uri = Uri.tryParse(raw); // Metni URL'ye cevir
    if (uri == null || !uri.hasScheme) return null; // Gecersiz URL
    return uri; // Kullanilacak manifest URL'i
  }

  Future<AppUpdateInfo?> checkForUpdate() async {
    if (!Platform.isAndroid) return null; // Sadece Android APK gunceller

    final manifestUri = _resolvedManifestUri; // Manifest adresini al
    if (manifestUri == null) return null; // Adres yoksa kontrol yok

    final version = await currentVersion(); // Cihazdaki versionCode
    final response = await _dio.getUri<Map<String, dynamic>>(
      manifestUri, // Sunucudaki update.json veya /app-update
      options: Options(
        receiveTimeout: const Duration(seconds: 10), // Hizli kontrol
        validateStatus: (status) => status == 200, // Sadece 200 basarili
      ),
    );

    final info = AppUpdateInfo.fromJson(
      response.data ?? const <String, dynamic>{}, // Bos cevap korumasi
      manifestUri: manifestUri, // Relative apkUrl icin taban URL
      currentVersionCode: version.versionCode, // Zorunlu update hesabi
    );

    if (!info.enabled || info.versionCode <= version.versionCode) {
      return null; // Kapaliysa veya yeni degilse guncelleme yok
    }

    return info; // Kullaniciya gosterilecek guncelleme
  }

  Future<AppVersionInfo> currentVersion() async {
    if (!Platform.isAndroid) return const AppVersionInfo(); // Android disi yok

    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'getVersionInfo',
      ); // Native taraftan versionCode al
      return AppVersionInfo(versionCode: _asInt(raw?['versionCode']));
    } catch (_) {
      return const AppVersionInfo(); // Kanal hatasinda guvenli varsayilan
    }
  }

  Future<String> downloadUpdate(
    AppUpdateInfo update, {
    void Function(int received, int total)? onProgress, // UI progress callback
  }) async {
    final temp = await getTemporaryDirectory(); // Uygulama gecici klasoru
    final dir = Directory('${temp.path}${Platform.pathSeparator}updates');
    if (!await dir.exists()) {
      await dir.create(recursive: true); // Update klasoru yoksa olustur
    }

    final file = File(
      '${dir.path}${Platform.pathSeparator}musicaly-${update.versionCode}.apk',
    ); // Indirilecek APK dosyasi
    if (await file.exists()) {
      await file.delete(); // Eski yarim indirmeyi temizle
    }

    await _dio.download(
      update.apkUri.toString(), // APK URL'i
      file.path, // Yerel APK yolu
      options: Options(
        responseType: ResponseType.bytes, // Ham dosya indir
        headers: const {
          'Accept': 'application/vnd.android.package-archive,*/*',
        }, // APK kabul et
        validateStatus: (status) =>
            status != null && status >= 200 && status < 300, // 2xx yeterli
      ),
      onReceiveProgress: onProgress, // Indirme yuzdesi
    );

    if (update.apkSizeBytes != null) {
      final actual = await file.length(); // Indirilen boyut
      if (actual != update.apkSizeBytes) {
        throw AppUpdateException('Indirilen APK boyutu beklenenle uyusmuyor.');
      }
    }

    if (update.sha256 != null && update.sha256!.isNotEmpty) {
      final actualHash = sha256.convert(await file.readAsBytes()).toString();
      if (actualHash.toLowerCase() != update.sha256!.toLowerCase()) {
        throw AppUpdateException('Indirilen APK dogrulanamadi.');
      }
    } // APK hash'i manifest ile ayni mi?

    return file.path; // Native kuruluma verilecek yol
  }

  Future<void> installApk(String path) async {
    try {
      await _channel.invokeMethod<void>('installApk', {'path': path});
    } on PlatformException catch (e) {
      if (e.code == 'install_permission_required') {
        throw const UpdateInstallPermissionRequired(); // Kaynak izni gerekli
      }
      throw AppUpdateException(e.message ?? 'APK kurulum ekrani acilamadi.');
    }
  }
}

class AppVersionInfo {
  const AppVersionInfo({this.versionCode = 0}); // Mevcut APK build numarasi

  final int versionCode; // Android versionCode
}

class AppUpdateInfo {
  const AppUpdateInfo({
    required this.enabled, // Guncelleme aktif mi?
    required this.versionCode, // Sunucudaki yeni versionCode
    required this.versionName, // Kullaniciya gorunen surum
    required this.apkUri, // APK indirme adresi
    required this.mandatory, // Zorunlu guncelleme mi?
    this.releaseNotes, // Kisa surum notu
    this.apkSizeBytes, // Dosya boyutu kontrolu
    this.sha256, // Hash kontrolu
  });

  final bool enabled; // Manifest aktif/pasif
  final int versionCode; // Karsilastirma numarasi
  final String versionName; // Diyalog basligi
  final Uri apkUri; // Cozulmus APK URL'i
  final bool mandatory; // Kapatilamaz diyalog icin
  final String? releaseNotes; // Opsiyonel not
  final int? apkSizeBytes; // Opsiyonel boyut
  final String? sha256; // Opsiyonel sha256

  factory AppUpdateInfo.fromJson(
    Map<String, dynamic> json, {
    required Uri manifestUri, // Relative APK URL tabani
    required int currentVersionCode, // Minimum surum kontrolu
  }) {
    final enabled = _asBool(json['enabled'], defaultValue: true); // Acik mi?
    final versionCode = _asInt(json['versionCode']); // Yeni build numarasi
    final versionName = json['versionName']?.toString().trim() ?? ''; // Etiket
    final apkUrl = json['apkUrl']?.toString().trim() ?? ''; // APK adresi

    if (versionCode <= 0 || apkUrl.isEmpty) {
      return AppUpdateInfo(
        enabled: false,
        versionCode: versionCode,
        versionName: versionName,
        apkUri: manifestUri,
        mandatory: false,
      ); // Eksik manifesti sessizce kapat
    }

    final apkUri = manifestUri.resolve(apkUrl); // Relative URL'i tamamla
    if (apkUri.scheme != 'https' && apkUri.scheme != 'http') {
      throw AppUpdateException('Guncelleme APK adresi gecersiz.');
    }

    final minimumVersionCode = _asInt(json['minimumSupportedVersionCode']);
    final forcedByMinimum =
        minimumVersionCode > 0 && currentVersionCode < minimumVersionCode;

    return AppUpdateInfo(
      enabled: enabled,
      versionCode: versionCode,
      versionName: versionName.isEmpty ? 'v$versionCode' : versionName,
      apkUri: apkUri,
      mandatory: forcedByMinimum || _asBool(json['mandatory']),
      releaseNotes: json['releaseNotes']?.toString().trim(),
      apkSizeBytes: _asNullableInt(json['apkSizeBytes']),
      sha256: json['sha256']?.toString().trim(),
    ); // Manifest modelini hazirla
  }
}

class AppUpdateException implements Exception {
  const AppUpdateException(this.message); // Kullaniciya gosterilecek hata

  final String message; // Hata metni

  @override
  String toString() => message; // Loglarda sade metin
}

class UpdateInstallPermissionRequired extends AppUpdateException {
  const UpdateInstallPermissionRequired()
    : super(
        'APK kurmak icin bu uygulamaya izin verin, sonra guncellemeyi tekrar baslatin.',
      ); // Bilinmeyen kaynak izni mesaji
}

int _asInt(Object? value) {
  if (value is int) return value; // Zaten int
  if (value is num) return value.toInt(); // Sayiyi int yap
  return int.tryParse(value?.toString() ?? '') ?? 0; // Metinden int oku
}

int? _asNullableInt(Object? value) {
  final parsed = _asInt(value); // Ortak donusum
  return parsed > 0 ? parsed : null; // 0 degerini yok say
}

bool _asBool(Object? value, {bool defaultValue = false}) {
  if (value is bool) return value; // Zaten bool
  final text = value?.toString().trim().toLowerCase(); // Metne cevir
  if (text == null || text.isEmpty) return defaultValue; // Bos ise varsayilan
  return text == '1' || text == 'true' || text == 'yes' || text == 'evet';
}
