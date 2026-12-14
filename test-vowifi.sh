#!/bin/bash
# Wait for WiFi to associate, then check whether IWLAN/VoWiFi engages.
set -uo pipefail
S=${ANDROID_SERIAL:?set ANDROID_SERIAL}
sh_(){ adb -s $S shell "$1" 2>/dev/null | tr -d '\r'; }
say(){ echo; echo "[$(date +%H:%M:%S)] $*"; }

adb -s $S root >/dev/null 2>&1; sleep 4
say "privileged flag check"
sh_ 'dumpsys package com.google.android.iwlan 2>/dev/null | grep -m1 -oE "PRIVILEGED" || echo "NOT PRIVILEGED"'
sh_ 'dumpsys package com.google.android.iwlan 2>/dev/null | grep -m1 -oE "android.permission.READ_PRIVILEGED_PHONE_STATE: granted=[a-z]+"'

say "waiting for WiFi association (up to 3 min)"
for i in $(seq 1 36); do
  ip=$(sh_ 'ip addr show wlan0 2>/dev/null | grep -m1 -oE "inet [0-9.]+"' )
  if [ -n "$ip" ]; then echo "  associated: $ip at t=$((i*5))s"; break; fi
  sleep 5
done
sh_ 'dumpsys wifi 2>/dev/null | grep -m1 -oE "SSID: [^,]+|mWifiInfo SSID=[^,]+"' | head -1
sh_ 'dumpsys connectivity 2>/dev/null | grep -m1 -oE "Active default network: [0-9]+"'

say "WFC settings"
sh_ 'sqlite3 /data/user_de/0/com.android.providers.telephony/databases/telephony.db "SELECT _id,carrier_name,wfc_ims_enabled,wfc_ims_mode FROM siminfo;"'
sh_ 'dumpsys activity service com.android.phone 2>/dev/null | grep -m2 -iE "isWfcEnabledByUser|isOnWfc" | sed "s/^ *//"'

say "clearing log and triggering IMS re-eval (60s)"
sh_ 'logcat -c' >/dev/null 2>&1
sh_ 'am broadcast -a android.telephony.action.CARRIER_CONFIG_CHANGED --ei phone 0 --ei subId 1' >/dev/null 2>&1
sleep 60

say "IWLAN evidence"
sh_ 'logcat -d 2>/dev/null | grep -aiE "iwlan|epdg|ike|ipsec|wfc" | grep -avE "adbd|AppOpService" | tail -12' | cut -c1-150
say "iwlan service running?"
sh_ 'dumpsys activity services com.google.android.iwlan 2>/dev/null | grep -m3 -E "ServiceRecord|isForeground|app=" | cut -c1-110'
say "VoLTE guard"
sh_ 'dumpsys activity service com.android.phone 2>/dev/null | grep -m1 -oE "mImsMmTelRegistrationState = [0-9]"'
