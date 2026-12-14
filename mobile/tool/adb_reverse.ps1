# Connects every USB-attached Android device to the local Laravel backend
# with `adb reverse`, so the app's http://127.0.0.1:8000 reaches this PC.
#
# Usage (from the mobile folder):
#   powershell -ExecutionPolicy Bypass -File tool\adb_reverse.ps1          # just set up the tunnel
#   powershell -ExecutionPolicy Bypass -File tool\adb_reverse.ps1 -Run     # ...then `flutter run`
#
# Re-run it after unplugging the phone or restarting adb.

param(
    [int]$Port = 8000,
    [switch]$Run
)

$ErrorActionPreference = 'Stop'

# Find adb: PATH first, then the Android SDK locations Android Studio uses.
$adb = (Get-Command adb -ErrorAction SilentlyContinue).Source
if (-not $adb) {
    $candidates = @(
        "$env:ANDROID_HOME\platform-tools\adb.exe",
        "$env:ANDROID_SDK_ROOT\platform-tools\adb.exe",
        "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
    )
    $adb = $candidates | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
}
if (-not $adb) {
    Write-Error 'adb not found. Install Android SDK platform-tools or add adb to PATH.'
}

$devices = & $adb devices | Select-Object -Skip 1 |
    Where-Object { $_ -match '\tdevice$' } |
    ForEach-Object { ($_ -split "`t")[0] }

if (-not $devices) {
    Write-Error 'No authorized Android device. Plug in the phone, enable USB debugging and accept the prompt.'
}

foreach ($serial in $devices) {
    & $adb -s $serial reverse "tcp:$Port" "tcp:$Port" | Out-Null
    $mapped = & $adb -s $serial reverse --list | Select-String "tcp:$Port"
    if ($mapped) {
        Write-Host "[$serial] phone 127.0.0.1:$Port -> this PC 127.0.0.1:$Port" -ForegroundColor Green
    } else {
        Write-Error "[$serial] adb reverse failed."
    }
}

# Warn (don't fail) when the backend isn't up yet.
$listening = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue
if (-not $listening) {
    Write-Warning "Nothing is listening on port $Port. Start the backend: cd ..\backend; php artisan serve --port=$Port"
}

if ($Run) {
    flutter run
}
