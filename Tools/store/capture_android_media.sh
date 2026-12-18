#!/usr/bin/env bash
# Capture authentic Android Phone, 7-inch Tablet, and 10-inch Tablet screenshots
# plus 60fps commercial trailer motion clips using strictly ONE emulator at a time,
# and guarantee 0 virtual devices remain running on exit.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$REPO_ROOT"

ANDROID_SDK="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
ADB="$ANDROID_SDK/platform-tools/adb"
EMULATOR="$ANDROID_SDK/emulator/emulator"
PKG="com.loctandev.sakuraguitar"
ACT="$PKG/.MainActivity"
APK="$REPO_ROOT/android/app/build/outputs/apk/debug/app-debug.apk"

RAW_BASE="$REPO_ROOT/StoreAssets/Master/RawCaptures/android"
CLIP_BASE="$REPO_ROOT/StoreAssets/Master/TrailerSources"

SERIAL=""

cleanup() {
  echo "[cleanup] Resetting display overrides and shutting down all virtual devices..."
  if [ -n "$SERIAL" ] && "$ADB" devices | grep -q "$SERIAL"; then
    "$ADB" -s "$SERIAL" shell wm size reset >/dev/null 2>&1 || true
    "$ADB" -s "$SERIAL" shell wm density reset >/dev/null 2>&1 || true
    "$ADB" -s "$SERIAL" shell am broadcast -a com.android.systemui.demo -e command exit >/dev/null 2>&1 || true
    "$ADB" -s "$SERIAL" emu kill >/dev/null 2>&1 || true
  fi
  for s in $("$ADB" devices | awk '/^emulator-/{print $1}'); do
    "$ADB" -s "$s" emu kill >/dev/null 2>&1 || true
  done
  xcrun simctl shutdown all >/dev/null 2>&1 || true
  sleep 2
  echo "[cleanup] Active emulators: $("$ADB" devices | grep -c '^emulator-' || true)"
}
trap cleanup EXIT INT TERM

echo "=== Step 1: Verify debug APK exists ==="
if [ ! -f "$APK" ]; then
  (cd "$REPO_ROOT/android" && ./gradlew assembleDebug --max-workers=4 --no-daemon -q)
fi

echo "=== Step 2: Ensure 0 virtual devices running before boot ==="
xcrun simctl shutdown all >/dev/null 2>&1 || true
for s in $("$ADB" devices | awk '/^emulator-/{print $1}'); do
  "$ADB" -s "$s" emu kill >/dev/null 2>&1 || true
done
"$ADB" kill-server >/dev/null 2>&1 || true
"$ADB" start-server >/dev/null 2>&1 || true
sleep 1

AVD_NAME="Pixel_10"
if ! "$EMULATOR" -list-avds | grep -qx "$AVD_NAME"; then
  AVD_NAME="$("$EMULATOR" -list-avds | head -n 1)"
fi
SERIAL="emulator-5554"
echo "=== Step 3: Booting single emulator ($AVD_NAME on $SERIAL) ==="
nohup "$EMULATOR" -avd "$AVD_NAME" -port 5554 -no-snapshot -no-boot-anim -no-audio -cores 4 >/tmp/sakura_emu_capture.log 2>&1 &

"$ADB" -s "$SERIAL" wait-for-device
echo "Connected to $SERIAL, waiting for sys.boot_completed..."
for _ in $(seq 1 90); do
  if [ "$("$ADB" -s "$SERIAL" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ]; then
    break
  fi
  sleep 1
done
sleep 3

"$ADB" -s "$SERIAL" shell input keyevent KEYCODE_WAKEUP || true
"$ADB" -s "$SERIAL" shell wm dismiss-keyguard || true
"$ADB" -s "$SERIAL" shell settings put global window_animation_scale 0.0 || true
"$ADB" -s "$SERIAL" shell settings put global transition_animation_scale 0.0 || true
"$ADB" -s "$SERIAL" shell settings put global animator_duration_scale 1.0 || true

# Clean SystemUI Demo Mode clock & battery
"$ADB" -s "$SERIAL" shell settings put global sysui_demo_allowed 1 || true
"$ADB" -s "$SERIAL" shell am broadcast -a com.android.systemui.demo -e command enter >/dev/null 2>&1 || true
"$ADB" -s "$SERIAL" shell am broadcast -a com.android.systemui.demo -e command clock -e hhmm 0941 >/dev/null 2>&1 || true
"$ADB" -s "$SERIAL" shell am broadcast -a com.android.systemui.demo -e command notifications -e visible false >/dev/null 2>&1 || true
"$ADB" -s "$SERIAL" shell am broadcast -a com.android.systemui.demo -e command battery -e level 100 -e plugged false >/dev/null 2>&1 || true
"$ADB" -s "$SERIAL" shell am broadcast -a com.android.systemui.demo -e command network -e wifi show -e level 4 -e mobile hide >/dev/null 2>&1 || true

echo "=== Step 4: Installing debug APK and pre-granting permissions ==="
"$ADB" -s "$SERIAL" install -r -g "$APK" >/dev/null
"$ADB" -s "$SERIAL" shell pm grant "$PKG" android.permission.RECORD_AUDIO >/dev/null 2>&1 || true
"$ADB" -s "$SERIAL" shell pm grant "$PKG" android.permission.POST_NOTIFICATIONS >/dev/null 2>&1 || true

set_display() {
  local size_spec="$1"
  local dpi_spec="$2"
  local rot_spec="$3"
  "$ADB" -s "$SERIAL" shell settings put system accelerometer_rotation 0
  "$ADB" -s "$SERIAL" shell wm size "$size_spec"
  "$ADB" -s "$SERIAL" shell wm density "$dpi_spec"
  "$ADB" -s "$SERIAL" shell settings put system user_rotation "$rot_spec"
  sleep 1.4
}

launch_and_snap() {
  local out_png="$1"
  local wait_sec="$2"
  shift 2
  "$ADB" -s "$SERIAL" shell am force-stop "$PKG"
  sleep 0.35
  "$ADB" -s "$SERIAL" shell am start -W -n "$ACT" --ez skip_streak_overlay true "$@" >/dev/null
  sleep "$wait_sec"
  mkdir -p "$(dirname "$out_png")"
  "$ADB" -s "$SERIAL" exec-out screencap -p > "$out_png"
}

record_clip() {
  local out_mp4="$1"
  local dur_sec="$2"
  local settle_sec="$3"
  shift 3
  "$ADB" -s "$SERIAL" shell am force-stop "$PKG"
  sleep 0.35
  "$ADB" -s "$SERIAL" shell am start -W -n "$ACT" --ez skip_streak_overlay true "$@" >/dev/null
  sleep "$settle_sec"
  local remote="/sdcard/sakura_clip.mp4"
  "$ADB" -s "$SERIAL" shell rm -f "$remote" || true
  "$ADB" -s "$SERIAL" shell screenrecord --bit-rate 16000000 --time-limit "$dur_sec" "$remote"
  mkdir -p "$(dirname "$out_mp4")"
  "$ADB" -s "$SERIAL" pull "$remote" "$out_mp4" >/dev/null
  "$ADB" -s "$SERIAL" shell rm -f "$remote" || true
}

for LANG_PAIR in "vi:vi-VN" "en-US:en-US"; do
  OUT_LOCALE="${LANG_PAIR%%:*}"
  APP_LOCALE="${LANG_PAIR##*:}"
  CLIP_LOCALE="vi"
  [ "$OUT_LOCALE" = "en-US" ] && CLIP_LOCALE="en"

  echo "=== Locale: $OUT_LOCALE ($APP_LOCALE) ==="
  "$ADB" -s "$SERIAL" shell cmd locale set-app-locales "$PKG" --locales "$APP_LOCALE" || true
  sleep 0.8

  # ------------------------------------------------------------------
  # A. ANDROID PHONE (1080x2400 @ 420dpi portrait + 2400x1080 landscape)
  # ------------------------------------------------------------------
  echo "  -> Capturing Android Phone screenshots ($OUT_LOCALE)..."
  set_display "1080x2400" "420" "0"
  P_DIR="$RAW_BASE/$OUT_LOCALE/phone"
  launch_and_snap "$P_DIR/01_tuner_acoustic.png"  1.5 --es start_tab tune --es instrument ACOUSTIC --ez demo_autoplay true
  launch_and_snap "$P_DIR/01b_tuner_classical.png" 1.3 --es start_tab tune --es instrument CLASSICAL
  launch_and_snap "$P_DIR/02_learn_home.png"      1.5 --es start_tab learn --ez demo_autoplay true
  launch_and_snap "$P_DIR/07_rhythm_capo.png"     1.6 --es open_route rhythm --ei initial_capo 2 --ez demo_autoplay true
  launch_and_snap "$P_DIR/08_songs_library.png"   1.5 --es start_tab library --ez demo_autoplay true
  launch_and_snap "$P_DIR/08b_paywall_pro.png"    1.5 --es start_tab library --es open_route paywall --ez demo_autoplay true

  # Landscape phone scenes (3D Hand, AI Tutor, 3D Highway, 6-Line Fingerstyle TAB)
  set_display "1080x2400" "420" "1"
  launch_and_snap "$P_DIR/03_hand3d_chords.png"     1.8 --es open_route chordLibrary --es ui_mode EASY
  launch_and_snap "$P_DIR/04_ai_tutor_pinpoint.png" 2.2 --es open_route firstSubLesson --es debug_tutor_demo muted
  launch_and_snap "$P_DIR/05_highway_3d.png"        4.4 --es open_route "playAlong:strum-g-d-em-c" --es ui_mode EASY --ez demo_autoplay true
  launch_and_snap "$P_DIR/06_fingerstyle_tab.png"   4.4 --es open_route "playAlong:song-fur-elise" --es ui_mode PRO --ez demo_autoplay true

  # Phone portrait live video clips (Tuner needle sweep & Acoustic->Classical morph, Learn scroll)
  set_display "1080x1920" "400" "0"
  record_clip "$CLIP_BASE/$CLIP_LOCALE/phone_tuner.mp4" 7 0.4 --es start_tab tune --es instrument ACOUSTIC --ez demo_autoplay true
  record_clip "$CLIP_BASE/$CLIP_LOCALE/phone_rhythm.mp4" 6 0.5 --es open_route rhythm --ei initial_capo 2 --ez demo_autoplay true

  # ------------------------------------------------------------------
  # B. ANDROID 7-INCH TABLET (1920x1200 @ 320dpi = 960x600dp 16:10)
  # ------------------------------------------------------------------
  echo "  -> Capturing 7-inch Tablet screenshots ($OUT_LOCALE, 1920x1200)..."
  set_display "1920x1200" "320" "0"
  T7_DIR="$RAW_BASE/$OUT_LOCALE/tablet-7"
  launch_and_snap "$T7_DIR/01_tuner_split.png"     1.5 --es start_tab tune --es instrument ACOUSTIC --ez demo_autoplay true
  launch_and_snap "$T7_DIR/02_hand3d_studio.png"   1.8 --es open_route chordLibrary --ei initial_capo 2
  launch_and_snap "$T7_DIR/03_highway_3d.png"      4.4 --es open_route "playAlong:strum-g-d-em-c" --es ui_mode EASY --ez demo_autoplay true
  launch_and_snap "$T7_DIR/04_learn_dashboard.png" 1.5 --es start_tab learn --ez demo_autoplay true
  launch_and_snap "$T7_DIR/05_fingerstyle_tab.png" 4.4 --es open_route "playAlong:song-beo-dat-may-troi" --es ui_mode PRO --ez demo_autoplay true
  launch_and_snap "$T7_DIR/06_songs_library.png"   1.5 --es start_tab library --ez demo_autoplay true

  # ------------------------------------------------------------------
  # C. ANDROID 10-INCH TABLET (2560x1600 @ 320dpi = 1280x800dp 16:10)
  # ------------------------------------------------------------------
  echo "  -> Capturing 10-inch Tablet screenshots ($OUT_LOCALE, 2560x1600)..."
  set_display "2560x1600" "320" "0"
  T10_DIR="$RAW_BASE/$OUT_LOCALE/tablet-10"
  launch_and_snap "$T10_DIR/01_hand3d_studio.png"   1.8 --es open_route chordLibrary --ei initial_capo 0
  launch_and_snap "$T10_DIR/02_tuner_split.png"     1.5 --es start_tab tune --es instrument CLASSICAL
  launch_and_snap "$T10_DIR/02b_tuner_acoustic.png" 1.5 --es start_tab tune --es instrument ACOUSTIC --ez demo_autoplay true
  launch_and_snap "$T10_DIR/03_highway_3d.png"      4.4 --es open_route "playAlong:strum-tet-festival" --es ui_mode EASY --ez demo_autoplay true
  launch_and_snap "$T10_DIR/04_learn_dashboard.png" 1.5 --es start_tab learn --ez demo_autoplay true
  launch_and_snap "$T10_DIR/05_fingerstyle_tab.png" 4.4 --es open_route "playAlong:song-fur-elise" --es ui_mode PRO --ez demo_autoplay true
  launch_and_snap "$T10_DIR/06_songs_library.png"   1.5 --es start_tab library --ez demo_autoplay true

  # ------------------------------------------------------------------
  # D. WIDESCREEN 1920x1080 LIVE MOTION CLIPS FOR COMMERCIAL TRAILER
  # ------------------------------------------------------------------
  echo "  -> Recording widescreen 1080p live motion clips ($OUT_LOCALE)..."
  set_display "1920x1080" "320" "0"
  record_clip "$CLIP_BASE/$CLIP_LOCALE/wide_tuner.mp4"   7 0.4 --es start_tab tune --es instrument ACOUSTIC --ez demo_autoplay true
  record_clip "$CLIP_BASE/$CLIP_LOCALE/wide_hand3d.mp4"  7 0.8 --es open_route chordLibrary --ez demo_autoplay true
  record_clip "$CLIP_BASE/$CLIP_LOCALE/wide_aitutor.mp4" 6 1.0 --es open_route firstSubLesson --es debug_tutor_demo muted --ez demo_autoplay true
  record_clip "$CLIP_BASE/$CLIP_LOCALE/wide_highway.mp4" 7 3.3 --es open_route "playAlong:strum-g-d-em-c" --es ui_mode EASY --ez demo_autoplay true
  record_clip "$CLIP_BASE/$CLIP_LOCALE/wide_tab.mp4"     6 3.3 --es open_route "playAlong:song-fur-elise" --es ui_mode PRO --ez demo_autoplay true
  record_clip "$CLIP_BASE/$CLIP_LOCALE/wide_rhythm.mp4"  6 0.4 --es open_route rhythm --ei initial_capo 2 --ez demo_autoplay true

  # Live scrolling clip of 90-Day Roadmap & 32 Songs Library
  "$ADB" -s "$SERIAL" shell am force-stop "$PKG"
  sleep 0.35
  "$ADB" -s "$SERIAL" shell am start -W -n "$ACT" --ez skip_streak_overlay true --es start_tab library --ez demo_autoplay true >/dev/null
  sleep 1.0
  REMOTE_LIB="/sdcard/sakura_lib.mp4"
  "$ADB" -s "$SERIAL" shell rm -f "$REMOTE_LIB" || true
  "$ADB" -s "$SERIAL" shell screenrecord --bit-rate 16000000 --time-limit 6 "$REMOTE_LIB" &
  REC_PID=$!
  sleep 1.0
  "$ADB" -s "$SERIAL" shell input swipe 960 860 960 280 900 || true
  sleep 1.4
  "$ADB" -s "$SERIAL" shell input swipe 960 860 960 280 900 || true
  sleep 1.4
  "$ADB" -s "$SERIAL" shell input swipe 960 320 960 860 900 || true
  wait "$REC_PID" || true
  "$ADB" -s "$SERIAL" pull "$REMOTE_LIB" "$CLIP_BASE/$CLIP_LOCALE/wide_songs.mp4" >/dev/null
  "$ADB" -s "$SERIAL" shell rm -f "$REMOTE_LIB" || true
done

echo "=== All captures complete! Exiting and shutting down emulator... ==="
