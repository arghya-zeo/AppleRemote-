# Apple Remote (untested source project)

Status: written but NOT compiled or tested. Expect to fix small compile errors.

## Build
1. Install Android Studio. File > Open > this folder. Let Gradle sync (needs internet).
2. Build > Build APK(s), or run `gradle assembleDebug`. APK: app/build/outputs/apk/debug/app-debug.apk
3. Copy the APK to your phone, allow "install unknown apps", install.
Release APK needs your own signing config.

## Connect TV
1. TV: Settings > Device Preferences > About > tap Build 7 times.
2. Developer options > USB debugging ON (and Network debugging if present).
3. Many Android 9 TVs need a one-time `adb tcpip 5555` from a PC over USB. Repeat after TV reboot.
4. Phone and TV on same Wi-Fi. Open Apple Remote; it scans for port 5555 and connects.
5. Tap Always allow on the TV's authorization prompt.

## Troubleshooting
- No TV found: port 5555 closed (redo tcpip step), or router has client isolation on. Use manual IP.
- Connection Failed: authorization prompt not accepted, or revoke USB debugging authorizations on TV and retry.
- Power does nothing: TV may ignore KEYCODE_POWER over ADB; the app only reports the command was sent.
- TV Offline: TV asleep or Wi-Fi dropped; app retries on resume.

Limits: discovery is a subnet port scan (no mDNS; Android 9 TCP/IP ADB is not advertised). Nothing has been tested on a real TV or MT5862.
