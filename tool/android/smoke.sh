#!/usr/bin/env bash
# Install the APK on the CI emulator, open it and fail if it does not stay up.
set -u
APK="$1"
PACKAGE=io.github.eugilvando.musictime.preview
OUT=dist/smoke
mkdir -p "$OUT"
note() { # level title file
  local text
  text=$(head -c 3500 "$3" | sed -e 's/%/%25/g' | awk '{printf "%s%%0A", $0}')
  echo "::$1 title=$2::$text"
}
adb install -r "$APK" || exit 1
adb shell pm grant "$PACKAGE" android.permission.POST_NOTIFICATIONS || true
adb logcat -c
adb shell am start -W -n "$PACKAGE/io.github.eugilvando.music_time.MainActivity" || exit 1
sleep 45
adb exec-out screencap -p > "$OUT/start.png"
adb logcat -d > "$OUT/logcat.txt"
grep -E "FATAL EXCEPTION|Unhandled Exception|E/flutter|E flutter|MissingPluginException|Fatal signal|UnsatisfiedLinkError|AndroidRuntime" "$OUT/logcat.txt" > "$OUT/errors.txt" || true
grep -E "flutter|MediaSession|ForegroundService|musictime" "$OUT/logcat.txt" | tail -40 > "$OUT/related.txt" || true
adb shell dumpsys media_session | grep -B3 -A12 "$PACKAGE" > "$OUT/session.txt" || true
adb shell dumpsys activity services "$PACKAGE" | grep -E "ServiceRecord|isForeground" > "$OUT/services.txt" || true
note notice "Emulator related log" "$OUT/related.txt"
note notice "Emulator media session" "$OUT/session.txt"
note notice "Emulator services" "$OUT/services.txt"
if [ -s "$OUT/errors.txt" ]; then note warning "Emulator errors" "$OUT/errors.txt"; fi
if ! adb shell pidof "$PACKAGE" >/dev/null; then
  note error "Emulator" "$OUT/errors.txt"
  echo "::error title=Emulator::The application is not running after 45 seconds"
  exit 1
fi
if grep -qE "FATAL EXCEPTION|Unhandled Exception|Fatal signal|UnsatisfiedLinkError" "$OUT/errors.txt"; then exit 1; fi
echo "::notice title=Emulator::The application opened and was still running after 45 seconds"
