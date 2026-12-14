#!/bin/bash
set -uo pipefail
S=${ANDROID_SERIAL:?set ANDROID_SERIAL}
D=/Users/emumba/Downloads/projects/moto-g-power-2024/ims-decomp

say(){ echo "[$(date +%H:%M:%S)] $*"; }

say "identity: $(adb -s $S shell 'getprop ro.build.version.release' 2>/dev/null | tr -d '\r')"

say "root + remount"
adb -s $S root >/dev/null 2>&1; sleep 4
adb -s $S remount >/dev/null 2>&1; sleep 2

say "push artifacts"
adb -s $S push "$D/vendor.mediatek.hardware.atci@1.0.so" /data/local/tmp/atci.so >/dev/null 2>&1
adb -s $S push "$D/ImsService-v9-signed.apk" /data/local/tmp/ImsService.apk >/dev/null 2>&1

say "install AT lib + v9 ImsService"
adb -s $S shell 'cp /data/local/tmp/atci.so /vendor/lib64/vendor.mediatek.hardware.atci@1.0.so && chmod 644 /vendor/lib64/vendor.mediatek.hardware.atci@1.0.so && restorecon /vendor/lib64/vendor.mediatek.hardware.atci@1.0.so 2>/dev/null; cp /data/local/tmp/ImsService.apk /system_ext/priv-app/ImsService/ImsService.apk && chmod 644 /system_ext/priv-app/ImsService/ImsService.apk; echo installed'

say "set IMS props to MATCH STOCK (volte only)"
adb -s $S shell 'setprop persist.vendor.mtk.volte.enable 1; setprop persist.vendor.mtk.vilte.enable 0; setprop persist.vendor.mtk.wfc.enable 0; setprop persist.vendor.mtk.viwifi.enable 0; setprop persist.vendor.mtk_dynamic_ims_switch 0; setprop persist.dbg.volte_avail_ovr 1; setprop persist.dbg.wfc_avail_ovr 1; echo props-set'
adb -s $S shell 'getprop persist.vendor.mtk.volte.enable; getprop persist.vendor.mtk.vilte.enable; getprop persist.vendor.mtk.wfc.enable; getprop persist.vendor.mtk.viwifi.enable'

say "reboot"
adb -s $S reboot
for i in $(seq 1 120); do sleep 5; [ "$(adb -s $S shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && { say "booted t=$(( i * 5 ))s"; break; }; done
sleep 50
adb -s $S root >/dev/null 2>&1; sleep 3

say "=== ATCHANNEL (expect 0 errors) ==="
adb -s $S logcat -d -b radio 2>/dev/null | grep -acE "commandFd < 0"

say "=== EIMSCFG (stock sends 1,0,0,0,1,1) ==="
adb -s $S logcat -d -b radio 2>/dev/null | grep -aE "EIMSCFG|triggerImsCfg" | tail -4 | cut -c1-175

say "=== EIMSREG (stock has +EIMSREGURI) ==="
adb -s $S logcat -d -b radio 2>/dev/null | grep -aE "EIMSREG|EMDSTATUS" | tail -5 | cut -c1-175

say "=== CIREPI / VOPS ==="
adb -s $S logcat -d -b radio 2>/dev/null | grep -aE "CIREPI|KEY_VOPS" | tail -4 | cut -c1-160

say "=== EREG (stock stat=1) ==="
adb -s $S logcat -d -b radio 2>/dev/null | grep -a "mMdEreg" | tail -2 | cut -c1-160

say "=== MMTEL (stock registered) ==="
adb -s $S shell 'dumpsys activity service com.android.phone 2>/dev/null | grep -m2 "IMS features registration state"'
adb -s $S shell 'dumpsys activity service com.android.phone 2>/dev/null | grep -m1 -oE "mImsRegistered=[a-z]+"'
adb -s $S shell 'dumpsys telephony.registry 2>/dev/null | grep -m1 -oE "mVopsSupport = [0-9] mEmcBearerSupport = [0-9]"'
