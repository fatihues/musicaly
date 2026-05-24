package com.musicaly.app.musicaly

import android.content.Intent // Kurulum ve ayar ekranlarini acar
import android.net.Uri // Paket ayar URL'i olusturur
import android.os.Build // Android surum kontrolu yapar
import android.provider.Settings // Bilinmeyen kaynak ayarini acar
import androidx.core.content.FileProvider // APK dosyasini guvenli paylasir
import com.ryanheise.audioservice.AudioServiceActivity // Ses servisi uyumlu activity
import io.flutter.embedding.engine.FlutterEngine // Flutter motoruna erisim
import io.flutter.plugin.common.MethodChannel // Flutter-native haberlesme
import java.io.File // APK dosyasi kontrolu

// Giris
// Sinif
class MainActivity : AudioServiceActivity() {
    private val updateChannelName = "com.musicaly.app.musicaly/app_update" // Kanal adi

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine) // Flutter pluginlerini bagla
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, updateChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) { // Flutter'dan gelen komutu sec
                    "getVersionInfo" -> result.success(versionInfo()) // VersionCode dondur
                    "installApk" -> {
                        val path = call.argument<String>("path") // APK yolu
                        if (path.isNullOrBlank()) {
                            result.error("invalid_path", "APK yolu bos.", null) // Yol yok
                            return@setMethodCallHandler
                        }
                        installApk(path, result) // Kurulum ekranini ac
                    }
                    else -> result.notImplemented() // Bilinmeyen komut
                }
            }
    }

    private fun versionInfo(): Map<String, Any> {
        val info = packageManager.getPackageInfo(packageName, 0) // Paket bilgisi
        val versionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.longVersionCode // Yeni Android versionCode
        } else {
            @Suppress("DEPRECATION")
            info.versionCode.toLong() // Eski Android versionCode
        }

        return mapOf("versionCode" to versionCode) // Flutter'a gereken tek deger
    }

    private fun installApk(path: String, result: MethodChannel.Result) {
        val file = File(path) // Indirilen APK
        if (!file.exists()) {
            result.error("missing_apk", "APK dosyasi bulunamadi.", null) // Dosya yok
            return
        }

        if (!canRequestPackageInstall()) {
            openInstallPermissionSettings() // Izin ekranini ac
            result.error(
                "install_permission_required",
                "Bilinmeyen uygulama yukleme izni gerekli.",
                null
            )
            return
        }

        val uri = FileProvider.getUriForFile(
            this,
            "$packageName.update_provider",
            file
        ) // APK icin content:// URL
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive") // APK MIME
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) // Activity disindan ac
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION) // Okuma izni ver
        }
        try {
            startActivity(intent) // Android kurulum ekranini ac
            result.success(true) // Flutter'a basarili don
        } catch (error: Exception) {
            result.error("install_failed", error.message, null) // Acilamadi
        }
    }

    private fun canRequestPackageInstall(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            packageManager.canRequestPackageInstalls() // Android 8+ izin kontrolu
        } else {
            true // Eski Android'de bu izin yok
        }
    }

    private fun openInstallPermissionSettings() {
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:$packageName")
            ) // Bu uygulamanin izin sayfasi
        } else {
            Intent(Settings.ACTION_SECURITY_SETTINGS) // Genel guvenlik ayari
        }
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) // Yeni ekran olarak ac
        try {
            startActivity(intent) // Ayarlar ekranini ac
        } catch (_: Exception) {
            // Ayar ekrani acilamazsa Flutter tarafinda kurulum hatasi gosterilir.
        }
    }
}
