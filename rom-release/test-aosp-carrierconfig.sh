#!/bin/bash
set -uo pipefail
S=${ANDROID_SERIAL:?set ANDROID_SERIAL}
D=/Users/emumba/Downloads/projects/moto-g-power-2024/ims-decomp
say(){ echo "[$(date +%H:%M:%S)] $*"; }

say "root + remount + install AOSP CarrierConfig"
adb -s $S root >/dev/null 2>&1; sleep 6
adb -s $S shell id | tr -d '\r' | cut -c1-18
adb -s $S remount >/dev/null 2>&1; sleep 2
adb -s $S push "$D/CarrierConfig-aosp.apk" /data/local/tmp/cc.apk >/dev/null 2>&1
adb -s $S shell 'cp /data/local/tmp/cc.apk /system_ext/priv-app/CarrierConfig/CarrierConfig.apk && chmod 644 /system_ext/priv-app/CarrierConfig/CarrierConfig.apk && echo installed'
adb -s $S shell 'sha256sum /system_ext/priv-app/CarrierConfig/CarrierConfig.apk | cut -c1-12'

say "reboot"
adb -s $S reboot
for i in $(seq 1 120); do sleep 5; [ "$(adb -s $S shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && { say "booted t=$(( i * 5 ))s"; break; }; done
sleep 60
adb -s $S root >/dev/null 2>&1; sleep 6

say "=== carrier config applied ==="
adb -s $S shell 'dumpsys carrier_config 2>/dev/null | grep -m2 -E "carrier_config_applied_bool|mConfigFromDefaultApp"' | cut -c1-110
say "=== crashes ==="
adb -s $S logcat -d -b crash 2>/dev/null | grep -acE "BackgroundServiceStartNotAllowed|FATAL"
say "=== config values (proves real config) ==="
adb -s $S shell 'dumpsys carrier_config 2>/dev/null | grep -aE "carrier_volte_available_bool|carrier_wfc_ims_available_bool" | head -4'
say "=== data ==="
adb -s $S shell 'dumpsys connectivity 2>/dev/null | grep -m1 -oE "ni\{MOBILE\[[A-Z]+\] [A-Z]+\}( extra: [^}]{0,30})?"'
adb -s $S shell 'dumpsys telephony.registry 2>/dev/null | grep -m1 -oE "mDataConnectionState=[-0-9]+"'
say "=== DNC gate ==="
adb -s $S shell 'dumpsys activity service com.android.phone 2>/dev/null | grep -m1 -oE "isConfigCarrierSpecific=[a-z]+"'
say "=== IMS ==="
adb -s $S shell 'dumpsys activity service com.android.phone 2>/dev/null | grep -m2 -E "mImsMmTelRegistrationState|mImsDataNetworkState="' | cut -c1-130
adb -s $S logcat -d -b radio 2>/dev/null | grep -acE "EIMSREG"
