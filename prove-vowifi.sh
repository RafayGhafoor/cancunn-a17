#!/bin/bash
# Gold-standard VoWiFi proof: kill cellular (airplane mode), keep WiFi, and see whether
# IMS stays registered. A registration with no cellular can only be IMS-over-WLAN.
set -uo pipefail
S=${ANDROID_SERIAL:?set ANDROID_SERIAL}
sh_(){ adb -s $S shell "$1" 2>/dev/null | tr -d '\r'; }
say(){ echo; echo "[$(date +%H:%M:%S)] $*"; }

adb -s $S root >/dev/null 2>&1; sleep 4
say "before"
echo "reg   : $(sh_ 'dumpsys activity service com.android.phone 2>/dev/null | grep -m1 -oE "mImsMmTelRegistrationState = [0-9]"')"
echo "wifi  : $(sh_ 'ip addr show wlan0 2>/dev/null | grep -m1 -oE "inet [0-9.]+"')"

say "airplane mode ON (cellular off), then re-enable WiFi only"
sh_ 'cmd connectivity airplane-mode enable' >/dev/null 2>&1
sleep 8
sh_ 'svc wifi enable; cmd wifi set-wifi-enabled enabled' >/dev/null 2>&1
sleep 25

say "state with NO cellular"
echo "airplane : $(sh_ 'settings get global airplane_mode_on')"
echo "wifi ip  : $(sh_ 'ip addr show wlan0 2>/dev/null | grep -m1 -oE "inet [0-9.]+"')"
echo "data reg : $(sh_ 'dumpsys telephony.registry 2>/dev/null | grep -m1 -oE "mDataRegState=[^,]+"')"
echo "IMS reg  : $(sh_ 'dumpsys activity service com.android.phone 2>/dev/null | grep -m1 -oE "mImsMmTelRegistrationState = [0-9]"')"
echo "isOnWfc  : $(sh_ 'logcat -d 2>/dev/null | grep -a "isOnWfc" | tail -1 | grep -oE "isOnWfc: [a-z]+"')"
echo "IMS bearer: $(sh_ 'dumpsys activity service com.android.phone 2>/dev/null | grep -m1 -oE "mImsDataNetworkState=[A-Z]+"')"

say "WLAN IMS evidence"
sh_ 'logcat -d 2>/dev/null | grep -aiE "IWLAN|epdg|ike|wfc" | grep -avE "adbd|ImageReader|AppOp" | tail -8' | cut -c1-145

say "restoring airplane mode OFF"
sh_ 'cmd connectivity airplane-mode disable' >/dev/null 2>&1
sleep 20
echo "airplane : $(sh_ 'settings get global airplane_mode_on')"
echo "IMS reg  : $(sh_ 'dumpsys activity service com.android.phone 2>/dev/null | grep -m1 -oE "mImsMmTelRegistrationState = [0-9]"')"
