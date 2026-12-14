#!/bin/bash
# Reliable 120Hz A/B: scroll Settings (always renders frames), remount AFTER each boot.
set -uo pipefail
S=${ANDROID_SERIAL:?set ANDROID_SERIAL}
say(){ echo; echo "[$(date +%H:%M:%S)] $*"; }
sh_(){ adb -s $S shell "$1" 2>/dev/null | tr -d '\r'; }

setprop_val(){ # $1 = value
  adb -s $S root >/dev/null 2>&1; sleep 4
  adb -s $S remount >/dev/null 2>&1; sleep 2
  sh_ "grep -q '^debug.sf.use_phase_offsets_as_durations' /vendor/build.prop \
      && sed -i 's/^debug.sf.use_phase_offsets_as_durations=.*/debug.sf.use_phase_offsets_as_durations=$1/' /vendor/build.prop \
      || echo 'debug.sf.use_phase_offsets_as_durations=$1' >> /vendor/build.prop"
  sh_ "grep '^debug.sf.use_phase_offsets_as_durations' /vendor/build.prop"
}

boot(){ adb -s $S reboot; for i in $(seq 1 120); do sleep 5; [ "$(adb -s $S shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; done; sleep 40; adb -s $S root >/dev/null 2>&1; sleep 4; }

run_case(){ # $1 = label
  sh_ 'input keyevent KEYCODE_WAKEUP' >/dev/null 2>&1; sleep 1
  sh_ 'wm dismiss-keyguard' >/dev/null 2>&1; sleep 1
  sh_ 'am start -a android.settings.SETTINGS' >/dev/null 2>&1; sleep 4
  sh_ 'dumpsys gfxinfo com.android.settings reset' >/dev/null 2>&1
  for i in $(seq 1 10); do
    sh_ 'input swipe 540 1900 540 700 180' >/dev/null 2>&1; sleep 0.4
    sh_ 'input swipe 540 700 540 1900 180' >/dev/null 2>&1; sleep 0.4
  done
  echo "--- $1 ---"
  sh_ 'dumpsys gfxinfo com.android.settings 2>/dev/null | grep -iE "Total frames rendered|Janky frames" | head -2'
  sh_ 'dumpsys gfxinfo com.android.settings framestats 2>/dev/null | grep -A200 "---PROFILEDATA---" | grep -c "^[0-9]"'
}

say "CASE A: prop=0"
setprop_val 0
boot
say "A prop=$(sh_ 'getprop debug.sf.use_phase_offsets_as_durations')"
run_case "A prop=0"

say "CASE B: prop=1 (stock)"
setprop_val 1
boot
say "B prop=$(sh_ 'getprop debug.sf.use_phase_offsets_as_durations')"
run_case "B prop=1"
