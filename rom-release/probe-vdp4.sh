#!/bin/bash
S="adb -s ${ANDROID_SERIAL:?set ANDROID_SERIAL}"
for i in $(seq 1 70); do sleep 5; bc=$($S shell getprop sys.boot_completed 2>/dev/null | tr -d '\r'); [ "$bc" = "1" ] && break; done
echo "boot done t=$(( i * 5 ))s"
sleep 40
$S root >/dev/null 2>&1; sleep 3
echo "===APK-VERSION==="
$S shell 'dumpsys package com.mediatek.ims | grep -m1 versionName; pidof com.mediatek.ims'
echo "===CRASHES==="
$S logcat -d -b crash 2>/dev/null | grep -acE "FATAL|NullPointerException" | head -1
echo "===RECEIVER==="
$S logcat -d -b radio 2>/dev/null | grep -a "ImsConfigEventReceiver" | tail -8 | cut -c1-175
echo "===VDP-CALLS==="
$S logcat -d -b radio 2>/dev/null | grep -aE "VOICE_DOMAIN|requestSetVoiceDomain" | tail -6 | cut -c1-175
echo "===OEM-AT==="
$S logcat -d -b radio 2>/dev/null | grep -aiE "CEVDP|sendRequestRaw|OEM_HOOK|invokeOem" | tail -6 | cut -c1-175
echo "===CIREPI==="
$S logcat -d -b radio 2>/dev/null | grep -aE "CIREPI|KEY_VOPS" | tail -4 | cut -c1-165
echo "===EREG==="
$S logcat -d -b radio 2>/dev/null | grep -a "mMdEreg" | tail -2 | cut -c1-165
echo "===EIMSREG==="
$S logcat -d -b radio 2>/dev/null | grep -aE "EIMSREG|EMDSTATUS" | tail -6 | cut -c1-165
echo "===MMTEL==="
$S shell 'dumpsys activity service com.android.phone | grep -m2 "IMS features registration state"'
echo "===VOPS==="
$S shell 'dumpsys telephony.registry | grep -m1 -oE "mVopsSupport = [0-9] mEmc"'
