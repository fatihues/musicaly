$ErrorActionPreference = "Stop"

$sdk = $env:ANDROID_HOME
if ([string]::IsNullOrWhiteSpace($sdk)) {
  $sdk = Join-Path $env:LOCALAPPDATA "Android\sdk"
}

$emulator = Join-Path $sdk "emulator\emulator.exe"
if (-not (Test-Path $emulator)) {
  throw "Android emulator.exe not found: $emulator"
}

Start-Process -FilePath $emulator -ArgumentList @(
  "-avd", "minnos_atd_api30",
  "-no-snapshot",
  "-no-boot-anim",
  "-memory", "512",
  "-gpu", "off",
  "-partition-size", "1024"
)
