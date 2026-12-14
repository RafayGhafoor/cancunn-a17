#!/bin/bash
set -uo pipefail
S=${ANDROID_SERIAL:?set ANDROID_SERIAL}
say(){ echo "[$(date +%H:%M:%S)] $*"; }

say "clear the support props that re-derive vilte/viwifi"
adb -s $S root >/dev/null 2>&1; sleep 3
adb -s $S shell 'setprop persist.vendor.vilte_support 0; setprop persist.vendor.viwifi_support 0; setprop persist.vendor.mtk.vilte.enable 0; setprop persist.vendor.mtk.viwifi.enable 0; setprop persist.vendor.mtk.volte.enable 1; setprop persist.vendor.mtk.wfc.enable 0; setprop persist.vendor.mtk_dynamic_ims_switch 0; echo set'
adb -s $S shell 'getprop persist.vendor.vilte_support; getprop persist.vendor.viwifi_support; getprop persist.vendor.mtk.vilte.enable; getprop persist.vendor.mtk.viwifi.enable'

say "reboot"
adb -s $S reboot
for i in $(seq 1 120); do sleep 5; [ "$(adb -s $S shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && { say "booted t=$(( i * 5 ))s"; break; }; done
sleep 55
adb -s $S root >/dev/null 2>&1; sleep 3

say "=== props after boot ==="
adb -s $S shell 'getprop persist.vendor.mtk.volte.enable; getprop persist.vendor.mtk.vilte.enable; getprop persist.vendor.mtk.wfc.enable; getprop persist.vendor.mtk.viwifi.enable'

say "=== EIMSCFG (target: matches stock 1,0,0,0,1,1) ==="
adb -s $S logcat -d -b radio 2>/dev/null | grep -aE "triggerImsCfg|EIMSCFG" | tail -4 | cut -c1-175

say "=== EIMSREG URC ==="
adb -s $S logcat -d -b radio 2>/dev/null | grep -aE "EIMSREG|EIMSRC|EMDSTATUS" | tail -6 | cut -c1-175

say "=== state ==="
adb -s $S shell 'dumpsys telephony.registry 2>/dev/null | grep -m1 -oE "mVopsSupport = [0-9] mEmcBearerSupport = [0-9]"'
adb -s $S logcat -d -b radio 2>/dev/null | grep -a "mMdEreg" | tail -2 | cut -c1-150
adb -s $S shell 'dumpsys activity service com.android.phone 2>/dev/null | grep -m2 -E "mImsRegistered=|IMS features registration state|mImsDataNetworkState="' | cut -c1-140
