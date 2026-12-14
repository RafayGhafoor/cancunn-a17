#!/bin/bash
set -uo pipefail
S=${ANDROID_SERIAL:?set ANDROID_SERIAL}
say(){ echo "[$(date +%H:%M:%S)] $*"; }

say "reboot"
adb -s $S reboot
for i in $(seq 1 120); do sleep 5; [ "$(adb -s $S shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && { say "booted t=$(( i * 5 ))s"; break; }; done
sleep 60
adb -s $S root >/dev/null 2>&1; sleep 6

say "=== props after boot (want vilte=0 viwifi=0 volte=1 wfc=0) ==="
adb -s $S shell 'getprop persist.vendor.mtk.volte.enable; getprop persist.vendor.mtk.vilte.enable; getprop persist.vendor.mtk.wfc.enable; getprop persist.vendor.mtk.viwifi.enable' | tr '\n' ' '; echo

say "=== EIMSCFG (stock: 1,0,0,0,1,1) ==="
adb -s $S logcat -d -b radio 2>/dev/null | grep -aE "triggerImsCfg|EIMSCFG" | tail -3 | cut -c1-175

say "=== EIMSREG URCs ==="
adb -s $S logcat -d -b radio 2>/dev/null | grep -aE "EIMSREG|EIMSRC|EMDSTATUS" | tail -6 | cut -c1-175

say "=== VOPS / EREG ==="
adb -s $S shell 'dumpsys telephony.registry 2>/dev/null | grep -m1 -oE "mVopsSupport = [0-9] mEmcBearerSupport = [0-9]"'
adb -s $S logcat -d -b radio 2>/dev/null | grep -a "mMdEreg" | tail -1 | cut -c1-150

say "=== IMS STATE ==="
adb -s $S shell 'dumpsys activity service com.android.phone 2>/dev/null | grep -m3 -E "mImsRegistered=|IMS features registration state|mImsDataNetworkState="' | cut -c1-140
