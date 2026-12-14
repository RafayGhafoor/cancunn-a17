#!/bin/bash
S="adb -s ${ANDROID_SERIAL:?set ANDROID_SERIAL}"
for i in $(seq 1 60); do sleep 5; bc=$($S shell getprop sys.boot_completed 2>/dev/null | tr -d '\r'); [ "$bc" = "1" ] && break; done
echo "boot done i=$i"
sleep 30
$S root >/dev/null 2>&1; sleep 3
# revert the failed props-test setting so the AP drives IMS config
$S shell 'setprop persist.vendor.mtk_dynamic_ims_switch 0; setprop persist.dbg.volte_avail_ovr 0; setprop persist.dbg.wfc_avail_ovr 0; setprop persist.vendor.mtk.wfc.enable 1; setprop persist.vendor.mtk.volte.enable 1; echo reverted'
sleep 8
echo "===ImsService-DEPLOYED==="
$S shell 'dumpsys package com.mediatek.ims | grep -m2 -E "versionName|lastUpdateTime"'
$S logcat -c -b radio 2>/dev/null
$S shell 'cmd connectivity airplane-mode enable' >/dev/null 2>&1
sleep 10
$S shell 'cmd connectivity airplane-mode disable' >/dev/null 2>&1
sleep 60
echo "===RIL-2122-SENT==="
$S logcat -d -b radio 2>/dev/null | grep -aE "SET_VOICE_DOMAIN|requestToString|VoiceDomain" | tail -4 | cut -c1-170
$S logcat -d -b all 2>/dev/null | grep -a "VOICE_DOMAIN" | grep -av "RILJ" | tail -4 | cut -c1-170
echo "===RECEIVER-LOG==="
$S logcat -d 2>/dev/null | grep -a "ImsConfigEventReceiver" | tail -6 | cut -c1-170
echo "===CIREPI/VOPS==="
$S logcat -d -b radio 2>/dev/null | grep -aE "CIREPI|KEY_VOPS|VOPS_IND" | tail -5 | cut -c1-170
echo "===EREG==="
$S logcat -d -b radio 2>/dev/null | grep -a "mMdEreg" | tail -2 | cut -c1-165
echo "===EIMSREG==="
$S logcat -d -b radio 2>/dev/null | grep -aE "EIMSREG|EMDSTATUS" | tail -6 | cut -c1-165
echo "===MMTEL==="
$S shell 'dumpsys activity service com.android.phone | grep -m2 "IMS features registration state"'
echo "===MMTEL-CAPS==="
$S shell 'dumpsys activity service com.android.phone | grep -m1 "mMmTelCapabilities"'
