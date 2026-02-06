<#
.SYNOPSIS
  One-click setup helper for emulator tooling (Windows).

.DESCRIPTION
  Installs dependencies (via winget), Python packages, Android SDK parts,
  creates an AVD, and optionally installs the mitmproxy cert and proxy.
#>
[CmdletBinding()]
param(
  [switch]$All,
  [switch]$InstallDeps,
  [switch]$InstallPython,
  [switch]$InstallAndroidStudio,
  [switch]$InstallOpenSSL,
  [switch]$InstallPythonPackages,
  [switch]$SetupAndroidSdk,
  [switch]$CreateAvd,
  [switch]$StartEmulator,
  [switch]$InstallMitmproxyCert,
  [switch]$SetProxy,
  [string]$AvdName = "Pixel_5",
  [string]$SystemImage = "system-images;android-32;default;x86_64",
  [string]$DeviceId = "pixel_5",
  [string]$ProxyHost = "192.168.1.xxx",
  [int]$ProxyPort = 8888
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Write-Step {
  param([string]$Message)
  Write-Host "==> $Message" -ForegroundColor Cyan
}

function Write-Warn {
  param([string]$Message)
  Write-Host "WARN: $Message" -ForegroundColor Yellow
}

function Fail {
  param([string]$Message)
  throw $Message
}

function Test-Admin {
  $current = [Security.Principal.WindowsIdentity]::GetCurrent()
  $principal = New-Object Security.Principal.WindowsPrincipal($current)
  return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Ensure-Admin {
  if (-not (Test-Admin)) {
    Fail "Please run PowerShell as Administrator."
  }
}

function Ensure-Winget {
  if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    Fail "winget not found. Install App Installer from Microsoft Store."
  }
}

function Install-WingetPackage {
  param([string]$Id, [string]$Name)
  Write-Step "Checking $Name"
  $installed = winget list --id $Id -e | Select-String -Pattern $Id -SimpleMatch
  if ($installed) {
    Write-Step "$Name already installed"
    return
  }
  Write-Step "Installing $Name"
  winget install -e --id $Id --accept-package-agreements --accept-source-agreements
}

function Install-OpenSsl {
  $ids = @("ShiningLight.OpenSSL.Light", "ShiningLight.OpenSSL")
  foreach ($id in $ids) {
    try {
      Install-WingetPackage -Id $id -Name "OpenSSL"
      return
    } catch {
      Write-Warn "OpenSSL install failed with id $id"
    }
  }
  Write-Warn "OpenSSL not installed. Install it manually and add to PATH."
}

function Get-AndroidSdkRoot {
  if ($env:ANDROID_SDK_ROOT) { return $env:ANDROID_SDK_ROOT }
  if ($env:ANDROID_HOME) { return $env:ANDROID_HOME }
  return (Join-Path $env:LOCALAPPDATA "Android\Sdk")
}

function Get-SdkManager {
  $sdk = Get-AndroidSdkRoot
  $candidates = @(
    Join-Path $sdk "cmdline-tools\latest\bin\sdkmanager.bat",
    Join-Path $sdk "cmdline-tools\bin\sdkmanager.bat",
    Join-Path $sdk "tools\bin\sdkmanager.bat"
  )
  foreach ($c in $candidates) {
    if (Test-Path $c) { return $c }
  }
  Fail "sdkmanager.bat not found. Install Android Studio and cmdline-tools."
}

function Get-AvdManager {
  $sdk = Get-AndroidSdkRoot
  $candidates = @(
    Join-Path $sdk "cmdline-tools\latest\bin\avdmanager.bat",
    Join-Path $sdk "cmdline-tools\bin\avdmanager.bat",
    Join-Path $sdk "tools\bin\avdmanager.bat"
  )
  foreach ($c in $candidates) {
    if (Test-Path $c) { return $c }
  }
  Fail "avdmanager.bat not found. Install Android Studio and cmdline-tools."
}

function Get-Adb {
  $sdk = Get-AndroidSdkRoot
  $adb = Join-Path $sdk "platform-tools\adb.exe"
  if (Test-Path $adb) { return $adb }
  $cmd = Get-Command adb -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Path }
  Fail "adb not found. Install Android SDK platform-tools."
}

function Get-Emulator {
  $sdk = Get-AndroidSdkRoot
  $emu = Join-Path $sdk "emulator\emulator.exe"
  if (Test-Path $emu) { return $emu }
  $cmd = Get-Command emulator -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Path }
  Fail "emulator.exe not found. Install Android SDK emulator."
}

function Get-OpenSsl {
  $cmd = Get-Command openssl -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Path }
  $candidates = @(
    "C:\Program Files\OpenSSL-Win64\bin\openssl.exe",
    "C:\Program Files\OpenSSL-Win32\bin\openssl.exe"
  )
  foreach ($c in $candidates) {
    if (Test-Path $c) { return $c }
  }
  Fail "openssl not found. Install OpenSSL and add to PATH."
}

function Install-PythonPackages {
  Write-Step "Installing Python packages"
  if (Get-Command python -ErrorAction SilentlyContinue) {
    & python -m pip install --upgrade pip
    & python -m pip install colorama mitmproxy PySocks frida-tools frida
    return
  }
  if (Get-Command py -ErrorAction SilentlyContinue) {
    & py -3 -m pip install --upgrade pip
    & py -3 -m pip install colorama mitmproxy PySocks frida-tools frida
    return
  }
  Fail "Python not found in PATH. Install Python and restart the shell."
}

function Setup-AndroidSdk {
  $sdkmanager = Get-SdkManager
  Write-Step "Accepting Android SDK licenses (follow prompts)"
  & $sdkmanager --licenses | Out-Host

  Write-Step "Installing platform-tools, emulator, platform, system image"
  & $sdkmanager "platform-tools" "emulator" "platforms;android-32" $SystemImage | Out-Host
}

function Create-Avd {
  $avdmanager = Get-AvdManager
  $avdDir = Join-Path $env:USERPROFILE ".android\avd\$AvdName.avd"
  if (Test-Path $avdDir) {
    Write-Step "AVD already exists: $AvdName"
    return
  }
  Write-Step "Creating AVD: $AvdName"
  & $avdmanager create avd -n $AvdName -k $SystemImage -d $DeviceId --force | Out-Host
}

function Start-Emulator {
  $emulator = Get-Emulator
  Write-Step "Starting emulator with writable system"
  Start-Process -FilePath $emulator -ArgumentList "-avd $AvdName -writable-system"
  Write-Step "Emulator started. Wait for boot, then run adb root/remount."
}

function Install-MitmproxyCert {
  $adb = Get-Adb
  $openssl = Get-OpenSsl
  $cert = Join-Path $env:USERPROFILE ".mitmproxy\mitmproxy-ca-cert.cer"
  if (-not (Test-Path $cert)) {
    Fail "mitmproxy cert not found. Run mitmdump once to generate it."
  }

  $hashOutput = & $openssl x509 -inform PEM -subject_hash_old -in $cert -noout
  $hash = ($hashOutput | Select-Object -First 1).Trim()
  if (-not $hash) {
    Fail "Failed to compute cert hash."
  }

  Write-Step "Pushing cert to emulator"
  & $adb root | Out-Host
  & $adb remount | Out-Host
  & $adb push $cert "/sdcard/Download/" | Out-Host
  & $adb shell "mv /sdcard/Download/mitmproxy-ca-cert.cer /system/etc/security/cacerts/$hash.0" | Out-Host
  & $adb shell "chown root:root /system/etc/security/cacerts/$hash.0" | Out-Host
  & $adb shell "chmod 644 /system/etc/security/cacerts/$hash.0" | Out-Host
  & $adb reboot | Out-Host
}

function Set-AndroidProxy {
  $adb = Get-Adb
  Write-Step "Setting Android proxy"
  & $adb shell "settings put global http_proxy $ProxyHost:$ProxyPort" | Out-Host
}

# Default behavior: run -All if no switches provided.
$anySwitch = $All -or $InstallDeps -or $InstallPython -or $InstallAndroidStudio -or `
  $InstallOpenSSL -or $InstallPythonPackages -or $SetupAndroidSdk -or $CreateAvd -or `
  $StartEmulator -or $InstallMitmproxyCert -or $SetProxy

if (-not $anySwitch) { $All = $true }

if ($All) {
  $InstallDeps = $true
  $InstallPythonPackages = $true
  $SetupAndroidSdk = $true
  $CreateAvd = $true
}

$needsWinget = $InstallDeps -or $InstallPython -or $InstallAndroidStudio -or $InstallOpenSSL
if ($needsWinget) {
  Ensure-Admin
  Ensure-Winget
}

if ($InstallDeps -or $InstallPython) {
  Install-WingetPackage -Id "Python.Python.3" -Name "Python 3"
}

if ($InstallDeps -or $InstallAndroidStudio) {
  Install-WingetPackage -Id "Google.AndroidStudio" -Name "Android Studio"
}

if ($InstallDeps -or $InstallOpenSSL) {
  Install-OpenSsl
}

if ($InstallPythonPackages) {
  Install-PythonPackages
}

if ($SetupAndroidSdk) {
  Setup-AndroidSdk
}

if ($CreateAvd) {
  Create-Avd
}

if ($StartEmulator) {
  Start-Emulator
}

if ($InstallMitmproxyCert) {
  Install-MitmproxyCert
}

if ($SetProxy) {
  Set-AndroidProxy
}

Write-Step "Done."
