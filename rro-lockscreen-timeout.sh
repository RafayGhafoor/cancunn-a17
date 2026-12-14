#!/bin/bash
# Install the SystemUI RRO raising config_lockScreenDisplayTimeout 10000 -> 60000,
# then verify the lock screen no longer blanks after 10s.
set -uo pipefail
S=${ANDROID_SERIAL:?set ANDROID_SERIAL}
say(){ echo; echo "[$(date +%H:%M:%S)] $*"; }
sh_(){ adb -s $S shell "$1" 2>/dev/null | tr -d '\r'; }

adb -s $S root >/dev/null 2>&1; sleep 4

say "install overlay"
adb -s $S install -r -d /tmp/rro/overlay.apk 2>&1 | tail -2

say "enable overlay"
sh_ 'cmd overlay enable com.cancunn.overlay.lockscreentimeout; cmd overlay list 2>/dev/null | grep -i lockscreentimeout'

say "reboot so SystemUI re-applies its window params"
adb -s $S reboot
for i in $(seq 1 120); do sleep 5; [ "$(adb -s $S shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && { say "booted t=$((i*5))s"; break; }; done
sleep 45
adb -s $S root >/dev/null 2>&1; sleep 4

say "overlay enabled after boot?"
sh_ 'cmd overlay list 2>/dev/null | grep -i lockscreentimeout'

say "window userActivityTimeout now (want 60000)"
sh_ 'dumpsys window windows 2>/dev/null | grep -o "userActivityTimeout=[0-9]*" | sort | uniq -c'

say "TEST: wake and hold for 25s (was blanking at 10s)"
sh_ 'input keyevent KEYCODE_WAKEUP' >/dev/null 2>&1
for t in 5 12 20 25; do
  sleep $(( t == 5 ? 5 : 7 ))
  echo "  t=${t}s wakefulness=$(sh_ 'dumpsys power 2>/dev/null | grep -m1 -oE "mWakefulness=[A-Z]+"')"
done

say "sleep trigger in the last window (should NOT be a timeout at ~10s)"
sh_ 'logcat -d 2>/dev/null | grep -aiE "Going to sleep due to timeout|Powering off display group due to timeout" | tail -3' | cut -c1-140
