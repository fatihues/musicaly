param(
    [string]$DeviceId = "ugh67dbu4peeeyz9",
    [string]$ApiBase = "https://api.fatihuesmedia.com.tr"
)

$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$ApkPath = Join-Path $Root "build\app\outputs\flutter-apk\app-debug.apk"

adb -s $DeviceId reverse --remove-all 2>$null | Out-Null

flutter build apk `
    --debug `
    --target-platform android-arm64 `
    "--dart-define=MUSICALY_AUDIO_API_BASE=$ApiBase"

adb -s $DeviceId install -r $ApkPath
adb -s $DeviceId shell am force-stop com.musicaly.app.musicaly
adb -s $DeviceId shell monkey -p com.musicaly.app.musicaly -c android.intent.category.LAUNCHER 1 | Out-Null

Write-Host "Musicaly APK hazir. API: $ApiBase"
