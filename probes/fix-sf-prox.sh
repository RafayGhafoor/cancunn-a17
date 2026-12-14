#!/bin/bash
# Fix 120Hz jank (SF phase offsets) + verify proximity during an in-call-like state.
set -uo pipefail
S=${ANDROID_SERIAL:?set ANDROID_SERIAL}
say(){ echo; echo "[$(date +%H:%M:%S)] $*"; }
sh_(){ adb -s $S shell "$1" 2>/dev/null | tr -d '\r'; }

adb -s $S root >/dev/null 2>&1; sleep 5
say "BEFORE: prop=$(sh_ 'getprop debug.sf.use_phase_offsets_as_durations')"

say "baseline jank (3 shade pulls)"
sh_ 'dumpsys gfxinfo com.android.systemui reset >/dev/null 2>&1'
for i in 1 2 3; do sh_ 'input swipe 540 2200 540 700 250' >/dev/null 2>&1; sleep 1; sh_ 'input keyevent KEYCODE_BACK' >/dev/null 2>&1; sleep 1; done
sh_ 'dumpsys gfxinfo com.android.systemui 2>/dev/null | grep -m1 -i "Janky frames"'

say "apply stock phase-offset setting"
sh_ 'setprop debug.sf.use_phase_offsets_as_durations 1; echo set=$(getprop debug.sf.use_phase_offsets_as_durations)'

say "reboot to load prop into SurfaceFlinger"
adb -s $S reboot
for i in $(seq 1 120); do sleep 5; [ "$(adb -s $S shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && { say "booted t=$(( i*5 ))s"; break; }; done
sleep 45
adb -s $S root >/dev/null 2>&1; sleep 5

say "AFTER: prop=$(sh_ 'getprop debug.sf.use_phase_offsets_as_durations')"
say "AFTER jank (3 shade pulls)"
sh_ 'dumpsys gfxinfo com.android.systemui reset >/dev/null 2>&1'
for i in 1 2 3; do sh_ 'input swipe 540 2200 540 700 250' >/dev/null 2>&1; sleep 1; sh_ 'input keyevent KEYCODE_BACK' >/dev/null 2>&1; sleep 1; done
sh_ 'dumpsys gfxinfo com.android.systemui 2>/dev/null | grep -m1 -i "Janky frames"'

say "display render rate"
sh_ 'dumpsys display 2>/dev/null | grep -m1 -oE "renderFrameRate [0-9.]+"'
sh_ 'dumpsys SurfaceFlinger 2>/dev/null | grep -m1 -oE "refresh-rate [0-9.]+|RefreshRate [0-9.]+"'

say "proximity: register a listener and read values"
sh_ 'dumpsys sensorservice 2>/dev/null | grep -A3 -i "proximity" | grep -m4 -oE "mn78xxx_p|last=[0-9.-]+|lastEvent"'

say "in-call screen-off plumbing present?"
sh_ 'dumpsys power 2>/dev/null | grep -m3 -iE "PROXIMITY|mProximityPositive"'
sh_ 'dumpsys deviceidle 2>/dev/null | head -3'

say "wifi enable + connect check"
sh_ 'svc wifi enable; cmd wifi set-wifi-enabled enabled' >/dev/null 2>&1
sleep 12
sh_ 'dumpsys wifi 2>/dev/null | grep -m2 -E "Wi-Fi is (enabled|disabled)|mNetworkInfo"'
sh_ 'ip addr show wlan0 2>/dev/null | grep -m1 "inet "'
