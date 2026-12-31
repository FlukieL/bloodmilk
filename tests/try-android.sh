#!/usr/bin/env bash
# Opens the built Android app in Google's emulator, which can run a phone's arm64 code on
# a PC, and takes pictures. The emulator's graphics are slow and partial, so a failure here
# can be the emulator's: read the log before you believe it. Needs KVM and the Android SDK.
set -uo pipefail
root=$(cd "$(dirname "$0")/.." && pwd); out=$root/build/try-android; image='system-images;android-35;google_apis;x86_64'; app=uk.co.lukeharper.bloodmilk
rm -rf "$out"; mkdir -p "$out"; cmd=$(ls -d "$ANDROID_HOME"/cmdline-tools/*/bin | tail -1)
export ANDROID_AVD_HOME=$out/avd; mkdir -p "$ANDROID_AVD_HOME"
PATH=$cmd:$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH
timeout 400 sdkmanager emulator platform-tools "$image" < <(yes 2>/dev/null) > "$out/sdk.txt" 2>&1 || { tr '\r' '\n' < "$out/sdk.txt" | tail -5; exit 1; }
echo no | avdmanager create avd -f -n bloodmilk -k "$image" -d pixel_6 > /dev/null || exit 1
emulator -avd bloodmilk -no-window -no-audio -no-boot-anim -no-snapshot -gpu swiftshader -memory 4096 -cores 4 > "$out/emulator.txt" 2>&1 & pid=$!
trap 'kill $pid 2>/dev/null' EXIT
timeout 90 adb wait-for-device || { echo 'the emulator did not start:'; tail -40 "$out/emulator.txt"; df -h "$out"; exit 1; }
for _ in $(seq 80); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ] && break; sleep 2; done
picture() { timeout 20 adb exec-out screencap -p > "$out/$1.png"; }
echo "can run: $(adb shell getprop ro.product.cpu.abilist)"; adb shell pm list features | grep vulkan
timeout 120 adb install -g "$(ls "$root"/dist/*.apk | tail -1)" || exit 1
adb logcat -c; adb shell am start -W -n $app/.MainActivity
sleep 25; picture start
adb shell input keyevent BACK; sleep 6; picture scene
adb shell input tap 500 1200; sleep 6; picture tapped
adb logcat -d > "$out/log.txt"
grep -iE "bloodmilk|SDL|vulkan|AndroidRuntime|DEBUG  |libc  " "$out/log.txt" | cut -c1-220 | head -150
bad=0
if [ -n "$(adb shell pidof $app)" ]; then echo 'pass  still running'; else echo 'FAIL  the app is not running'; bad=1; fi
if [ -n "${BLOODMILK_PRINT:-}" ]; then for p in "$out"/*.png; do
  python3 -c 'import sys; from PIL import Image; i = Image.open(sys.argv[1]).convert("RGB"); i.thumbnail((900, 900)); i.save(sys.argv[1] + ".jpg", quality=60)' "$p" && { echo "picture $(basename "$p")"; base64 -w0 "$p.jpg"; echo; }
done; fi
exit $bad
