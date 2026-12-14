#!/bin/bash
# Proper 120Hz phase-offset A/B: bake the prop into /vendor/build.prop (SF reads it at start),
# then measure with the screen AWAKE and unlocked.
set -uo pipefail
S=${ANDROID_SERIAL:?set ANDROID_SERIAL}
say(){ echo; echo "[$(date +%H:%M:%S)] $*"; }
sh_(){ adb -s $S shell "$1" 2>/dev/null | tr -d '\r'; }
wake(){
  sh_ 'input keyevent KEYCODE_WAKEUP' >/dev/null 2>&1; sleep 1
  sh_ 'input swipe 540 1800 540 600 200' >/dev/null 2>&1; sleep 1
  sh_ 'wm dismiss-keyguard' >/dev/null 2>&1; sleep 1
  sh_ 'input keyevent KEYCODE_HOME' >/dev/null 2>&1; sleep 2
}
measure(){
  sh_ 'dumpsys gfxinfo com.android.systemui reset' >/dev/null 2>&1
  for i in 1 2 3 4 5; do
    sh_ 'input swipe 540 2250 540 600 220' >/dev/null 2>&1; sleep 1
    sh_ 'input swipe 540 600 540 2250 220' >/dev/null 2>&1; sleep 1
  done
  sh_ 'dumpsys gfxinfo com.android.systemui 2>/dev/null | grep -iE "Total frames rendered|Janky frames" | head -2'
}

adb -s $S root >/dev/null 2>&1; sleep 5
say "screen state: $(sh_ 'dumpsys power | grep -m1 -oE "mWakefulness=[A-Z]+"')"

say "bake prop into /vendor/build.prop (overlay)"
adb -s $S remount >/dev/null 2>&1; sleep 2
sh_ 'grep -q "use_phase_offsets_as_durations" /vendor/build.prop || echo "debug.sf.use_phase_offsets_as_durations=1" >> /vendor/build.prop; grep "use_phase_offsets_as_durations" /vendor/build.prop'

say "boot A -> prop 0 baseline"
sh_ 'sed -i "s/^debug.sf.use_phase_offsets_as_durations=.*/debug.sf.use_phase_offsets_as_durations=0/" /vendor/build.prop'
adb -s $S reboot; for i in $(seq 1 120); do sleep 5; [ "$(adb -s $S shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; done
sleep 40; adb -s $S root >/dev/null 2>&1; sleep 4
wake
say "A: prop=$(sh_ 'getprop debug.sf.use_phase_offsets_as_durations') screen=$(sh_ 'dumpsys power | grep -m1 -oE "mWakefulness=[A-Z]+"')"
measure

say "boot B -> prop 1 (stock setting)"
sh_ 'sed -i "s/^debug.sf.use_phase_offsets_as_durations=.*/debug.sf.use_phase_offsets_as_durations=1/" /vendor/build.prop'
adb -s $S reboot; for i in $(seq 1 120); do sleep 5; [ "$(adb -s $S shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; done
sleep 40; adb -s $S root >/dev/null 2>&1; sleep 4
wake
say "B: prop=$(sh_ 'getprop debug.sf.use_phase_offsets_as_durations') screen=$(sh_ 'dumpsys power | grep -m1 -oE "mWakefulness=[A-Z]+"')"
measure

say "refresh info"
sh_ 'dumpsys display 2>/dev/null | grep -m1 -oE "renderFrameRate [0-9.]+"'
sh_ 'dumpsys SurfaceFlinger 2>/dev/null | grep -m2 -oE "refresh-rate [0-9.]+ Hz|ActiveMode"'
