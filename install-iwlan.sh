#!/bin/bash
# Install the AOSP IWLAN app into /system_ext via the remount overlay, then test VoWiFi.
set -uo pipefail
S=${ANDROID_SERIAL:?set ANDROID_SERIAL}
D=/Users/emumba/Downloads/projects/moto-g-power-2024/rom-release/iwlan
say(){ echo; echo "[$(date +%H:%M:%S)] $*"; }
sh_(){ adb -s $S shell "$1" 2>/dev/null | tr -d '\r'; }

adb -s $S root >/dev/null 2>&1; sleep 5
say "remount + install IWLAN app"
adb -s $S remount >/dev/null 2>&1; sleep 2
adb -s $S shell 'mkdir -p /system_ext/priv-app/Iwlan /system_ext/etc/permissions /system_ext/etc/sysconfig' 2>/dev/null
adb -s $S push "$D/Iwlan.apk" /system_ext/priv-app/Iwlan/Iwlan.apk >/dev/null 2>&1
adb -s $S push "$D/privapp-permlist_com.google.android.iwlan.xml" /system_ext/etc/permissions/ >/dev/null 2>&1
adb -s $S push "$D/sysconfig_com.google.android.iwlan.xml" /system_ext/etc/sysconfig/ >/dev/null 2>&1
sh_ 'chmod 644 /system_ext/priv-app/Iwlan/Iwlan.apk /system_ext/etc/permissions/privapp-permlist_com.google.android.iwlan.xml /system_ext/etc/sysconfig/sysconfig_com.google.android.iwlan.xml; echo placed'
sh_ 'ls -la /system_ext/priv-app/Iwlan/ | tail -1'

say "reboot"
adb -s $S reboot
for i in $(seq 1 150); do sleep 5; [ "$(adb -s $S shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && { say "booted t=$((i*5))s"; break; }; done
sleep 45
adb -s $S root >/dev/null 2>&1; sleep 5

say "IWLAN app installed?"
sh_ 'pm path com.google.android.iwlan 2>/dev/null || echo "NOT INSTALLED"'
sh_ 'dumpsys package com.google.android.iwlan 2>/dev/null | grep -m2 -E "versionName|codePath"'

say "IWLAN service running?"
sh_ 'dumpsys activity services com.google.android.iwlan 2>/dev/null | grep -m3 -E "ServiceRecord|app=" | cut -c1-110'

say "VoLTE guard (must stay 2)"
sh_ 'dumpsys activity service com.android.phone 2>/dev/null | grep -m1 -oE "mImsMmTelRegistrationState = [0-9]"'

say "WiFi + WFC state"
sh_ 'svc wifi enable' >/dev/null 2>&1
sleep 15
sh_ 'dumpsys wifi 2>/dev/null | grep -m1 -E "Wi-Fi is"'
sh_ 'ip addr show wlan0 2>/dev/null | grep -m1 "inet "'
sh_ 'sqlite3 /data/user_de/0/com.android.providers.telephony/databases/telephony.db "SELECT _id,carrier_name,wfc_ims_enabled,wfc_ims_mode FROM siminfo;" 2>/dev/null'
sh_ 'dumpsys activity service com.android.phone 2>/dev/null | grep -m2 -iE "isWfcEnabledByUser|isOnWfc|mWfcMode"' | cut -c1-110

say "IWLAN / ePDG tunnel evidence (wait 60s for setup)"
sleep 60
sh_ 'logcat -d 2>/dev/null | grep -aiE "iwlan|epdg|ike|ipsec" | tail -12' | cut -c1-150
sh_ 'dumpsys connectivity 2>/dev/null | grep -m2 -oE "ni\{WIFI\[[A-Z]+\][^}]{0,40}|IWLAN"'
