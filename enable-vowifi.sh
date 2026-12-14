#!/bin/bash
# Enable VoWiFi (wifi-preferred) and verify a real IWLAN registration.
# Guard: if VoLTE registration drops, report it so it can be reverted.
set -uo pipefail
S=${ANDROID_SERIAL:?set ANDROID_SERIAL}
say(){ echo; echo "[$(date +%H:%M:%S)] $*"; }
sh_(){ adb -s $S shell "$1" 2>/dev/null | tr -d '\r'; }

adb -s $S root >/dev/null 2>&1; sleep 5

say "baseline"
sh_ 'dumpsys activity service com.android.phone 2>/dev/null | grep -m1 -oE "mImsMmTelRegistrationState = [0-9]"'
sh_ 'getprop persist.vendor.mtk.wfc.enable'

say "enable WFC in siminfo (mode 2 = wifi preferred) + settings"
sh_ 'sqlite3 /data/user_de/0/com.android.providers.telephony/databases/telephony.db \
     "UPDATE siminfo SET wfc_ims_enabled=1, wfc_ims_mode=2 WHERE _id=1; SELECT _id,carrier_name,wfc_ims_enabled,wfc_ims_mode FROM siminfo;"'
sh_ 'settings put global wfc_ims_enabled 1; settings put global wfc_ims_mode 2; echo settings-set'

say "reboot"
adb -s $S reboot
for i in $(seq 1 120); do sleep 5; [ "$(adb -s $S shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && { say "booted t=$((i*5))s"; break; }; done
sleep 60
adb -s $S root >/dev/null 2>&1; sleep 5

say "WFC user/platform state"
sh_ 'dumpsys activity service com.android.phone 2>/dev/null | grep -iE "isWfcEnabledByUser|isWfcEnabledByPlatform" | head -2' | sed 's/^ *//'

say "VoLTE guard"
sh_ 'dumpsys activity service com.android.phone 2>/dev/null | grep -m1 -oE "mImsMmTelRegistrationState = [0-9]"'

say "siminfo after"
sh_ 'sqlite3 /data/user_de/0/com.android.providers.telephony/databases/telephony.db "SELECT _id,carrier_name,wfc_ims_enabled,wfc_ims_mode FROM siminfo;"'

say "IWLAN / WFC registration evidence"
sh_ 'logcat -d -b radio 2>/dev/null | grep -aiE "IWLAN|isOnWfc|WFC_" | tail -8' | cut -c1-150
sh_ 'logcat -d 2>/dev/null | grep -aiE "epdg|ike session|ikev2|WlanIms|sendBroadcastForEpdg" | tail -8' | cut -c1-150

say "Wi-Fi state"
sh_ 'dumpsys wifi 2>/dev/null | grep -m1 -E "Wi-Fi is"' 
sh_ 'ip addr show wlan0 2>/dev/null | grep -m1 "inet "'
