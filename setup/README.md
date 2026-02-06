# One-click setup (Windows)

This folder contains a PowerShell script that automates most of the setup.
It uses winget, the Android SDK tools, and pip.

## Quick start
1. Right click RunSetup.bat -> Run as administrator
2. Follow prompts for Android SDK licenses
3. If Android Studio opens a first-run wizard, finish it once

## What it does
- Installs Python 3 (winget)
- Installs Android Studio (winget)
- Installs OpenSSL (winget, best effort)
- Installs Python packages: colorama, mitmproxy, PySocks, frida, frida-tools
- Installs Android SDK components and creates AVD "Pixel_5"

## Optional steps
- Start emulator with writable system:
  powershell -File one_click_setup.ps1 -StartEmulator
- Install mitmproxy cert into emulator:
  powershell -File one_click_setup.ps1 -InstallMitmproxyCert
- Set emulator proxy:
  powershell -File one_click_setup.ps1 -SetProxy -ProxyHost 192.168.1.10 -ProxyPort 8888

## Notes
- You still need to start the emulator with -writable-system and run adb root/remount.
- Run mitmdump once to generate the cert:
  mitmdump -s proxyserver.py --listen-port 8888
