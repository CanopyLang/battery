#!/usr/bin/env bash
# check-on-emulator.sh — drive examples/batterytest on a headless emulator and print what the app
# heard: status, the primed changes reading, unplug, a temperature-only update (not delivered),
# level 42, the same level again (not delivered), plugged but not charging, unplug, plug in and
# charge, unsubscribe + subscribe (primed again).
# Build the APK first (canopy-native apk examples/batterytest --local). On the build box, from
# the package root:
#   canopy-remote run --mem 7G --tool canopy-native -- bash examples/batterytest/check-on-emulator.sh
# CANOPY_ANDROID_TOOLS: the dir holding sdk/ and the JDK (the box's build.env sets it).
set -u
[[ -f ~/.config/canopy/build.env ]] && . ~/.config/canopy/build.env
R=${CANOPY_REMOTE_REAL_HOME:-$HOME}
exec 9>"$R/.cache/canopy-emulator.lock"; flock 9
export CANOPY_EMU_AVD=batterytest CANOPY_EMU_RAM=3072 CANOPY_EMU_PORT=5600
T=${CANOPY_ANDROID_TOOLS:-$HOME/android-tools}; export ANDROID_SDK_ROOT=$T/sdk CANOPY_EMU_GPU=swangle_indirect
ADB=$ANDROID_SDK_ROOT/platform-tools/adb; S=emulator-5600
canopy-native emulator start || exit 1
a() { $ADB -s $S "$@"; }
a install -r -g examples/batterytest/dist/batterytest-debug.apk
a logcat -c
a shell dumpsys battery set ac 1; a shell dumpsys battery set status 2; a shell dumpsys battery set level 80
a shell monkey -p org.canopy.batterytest -c android.intent.category.LAUNCHER 1 >/dev/null
sleep 12
echo "--- unplug (status discharging)"; a shell dumpsys battery unplug; a shell dumpsys battery set status 3; sleep 4
echo "--- temperature only (no emit expected)"; a shell dumpsys battery set temp 310; sleep 3
echo "--- level 42"; a shell dumpsys battery set level 42; sleep 3
echo "--- level 42 again + voltage (no emit expected)"; a shell dumpsys battery set level 42; sleep 3
echo "--- plug ac, status not charging (a charge limit)"; a shell dumpsys battery set ac 1; a shell dumpsys battery set status 4; sleep 4
echo "--- unplug again"; a shell dumpsys battery unplug; sleep 4
echo "--- plug ac (status charging)"; a shell dumpsys battery set ac 1; a shell dumpsys battery set status 2; sleep 4
echo "--- toggle (unsubscribe/subscribe)"
a shell input tap 200 200; sleep 2; a shell input tap 200 200; sleep 3
a shell dumpsys battery reset
a logcat -d | grep -i "CanopyJS\|FATAL" | head -60
a shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; a shell cat /sdcard/u.xml | grep -o 'text="[^"]*"' | head -30
canopy-native emulator stop
