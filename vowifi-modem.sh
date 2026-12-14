#!/bin/bash
# Enable the modem-side WFC flag (persist.vendor.mtk.wfc.enable=1) and verify:
#  - VoLTE must stay registered (mImsMmTelRegistrationState == 2)
#  - EIMSCFG must not start advertising wfc in a way that breaks IMS
#  - a real IKE/IPsec SA to the Jazz ePDG should appear if VoWiFi actually starts
# Auto-reverts if VoLTE regresses.
set -uo pipefail
S=${ANDROID_SERIAL:?set ANDROID_SERIAL}
say(){ echo; echo "[$(date +%H:%M:%S)] $*"; }
sh_(){ adb -s $S shell "$1" 2>/dev/null | tr -d '\r'; }
reg_state(){ sh_ 'dumpsys activity service com.android.phone 2>/dev/null | grep -m1 -oE "mImsMmTelRegistrationState = [0-9]"' | grep -oE "[0-9]$"; }

adb -s $S root >/dev/null 2>&1; sleep 5
say "before: reg=$(reg_state) wfc_prop=$(sh_ 'getprop persist.vendor.mtk.wfc.enable')"

say "set persist.vendor.mtk.wfc.enable=1 (dynamic_ims_switch stays 0)"
sh_ 'setprop persist.vendor.mtk.wfc.enable 1; getprop persist.vendor.mtk.wfc.enable'

say "reboot"
adb -s $S reboot
for i in $(seq 1 120); do sleep 5; [ "$(adb -s $S shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && { say "booted t=$((i*5))s"; break; }; done
sleep 75
adb -s $S root >/dev/null 2>&1; sleep 6

R=$(reg_state)
say "after: reg=$R wfc_prop=$(sh_ 'getprop persist.vendor.mtk.wfc.enable') dyn=$(sh_ 'getprop persist.vendor.mtk_dynamic_ims_switch')"

say "EIMSCFG (must keep VoLTE usable)"
sh_ 'logcat -d -b radio 2>/dev/null | grep -aE "triggerImsCfg|EIMSCFG" | tail -3' | cut -c1-160

say "WFC/IWLAN evidence"
sh_ 'logcat -d -b radio 2>/dev/null | grep -aiE "IWLAN|isOnWfc|WFC_|WfcController" | tail -6' | cut -c1-150
sh_ 'logcat -d 2>/dev/null | grep -aiE "epdg|ike session|ikev2|WlanIms" | tail -6' | cut -c1-150
sh_ 'getprop | grep -iE "wfc|iwlan|epdg" | head -8'

say "wifi + ipsec"
sh_ 'ip addr show wlan0 2>/dev/null | grep -m1 "inet "'
sh_ 'dumpsys connectivity 2>/dev/null | grep -m1 -oE "Active default network: [0-9]+"'

if [ "$R" != "2" ]; then
  say "REGRESSION: VoLTE state=$R -> reverting persist.vendor.mtk.wfc.enable=0"
  sh_ 'setprop persist.vendor.mtk.wfc.enable 0'
  say "reverted to $(sh_ 'getprop persist.vendor.mtk.wfc.enable'); reboot to restore VoLTE"
  adb -s $S reboot >/dev/null 2>&1
fi
