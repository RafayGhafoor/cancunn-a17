#!/bin/bash
# VoWiFi test with a working WLAN: is WFC engaging, is a tunnel built, does IMS register over WLAN.
set -uo pipefail
S=${ANDROID_SERIAL:?set ANDROID_SERIAL}
sh_(){ adb -s $S shell "$1" 2>/dev/null | tr -d '\r'; }
say(){ echo; echo "[$(date +%H:%M:%S)] $*"; }

adb -s $S root >/dev/null 2>&1; sleep 4

say "preconditions"
echo "wifi ip    : $(sh_ 'ip addr show wlan0 2>/dev/null | grep -m1 -oE "inet [0-9.]+"')"
echo "iwlan app  : $(sh_ 'pm path com.google.android.iwlan 2>/dev/null || echo MISSING')"
echo "siminfo    : $(sh_ 'sqlite3 /data/user_de/0/com.android.providers.telephony/databases/telephony.db "SELECT wfc_ims_enabled,wfc_ims_mode FROM siminfo;"')"
echo "VoLTE      : $(sh_ 'dumpsys activity service com.android.phone 2>/dev/null | grep -m1 -oE "mImsMmTelRegistrationState = [0-9]"')"
echo "wfc prop   : $(sh_ 'getprop persist.vendor.mtk.wfc.enable')"

say "trigger IMS re-eval and watch 90s"
sh_ 'logcat -c' >/dev/null 2>&1
sh_ 'am broadcast -a android.telephony.action.CARRIER_CONFIG_CHANGED --ei phone 0 --ei subId 1' >/dev/null 2>&1
sleep 90

say "WFC engagement"
sh_ 'logcat -d 2>/dev/null | grep -a "isOnWfc" | tail -3' | cut -c1-90
sh_ 'dumpsys activity service com.android.phone 2>/dev/null | grep -m3 -iE "isWfcEnabledByUser|isOnWfc|mWfcMode|WifiCalling" | sed "s/^ *//"' | cut -c1-100

say "IWLAN service + tunnel"
sh_ 'dumpsys activity services com.google.android.iwlan 2>/dev/null | grep -m2 -E "ServiceRecord|isForeground" | cut -c1-100'
sh_ 'logcat -d 2>/dev/null | grep -aiE "iwlan|epdg|ike|ipsec|child session|tunnel" | grep -avE "adbd|AppOpService" | tail -10' | cut -c1-150

say "IMS registration state (WLAN vs LTE)"
sh_ 'dumpsys activity service com.android.phone 2>/dev/null | grep -m2 -E "mImsMmTelRegistrationState|mImsDataNetworkState=" | cut -c1-100'
sh_ 'logcat -d -b radio 2>/dev/null | grep -aiE "EIMSREG|IWLAN|wfc" | tail -6' | cut -c1-140

say "connectivity: any IWLAN network?"
sh_ 'dumpsys connectivity 2>/dev/null | grep -m2 -oE "ni\{WIFI\[[A-Z]+\][^}]{0,40}|IWLAN"'
