#!/bin/bash
S="adb -s ${ANDROID_SERIAL:?set ANDROID_SERIAL}"
for i in $(seq 1 70); do sleep 5; bc=$($S shell getprop sys.boot_completed 2>/dev/null | tr -d '\r'); [ "$bc" = "1" ] && break; done
echo "boot done t=$(( i * 5 ))s"
sleep 45
$S root >/dev/null 2>&1; sleep 3
echo "===CRASHES==="
$S logcat -d -b crash 2>/dev/null | grep -a "FATAL" | tail -2 | cut -c1-190
echo "===VDP-SEND==="
$S logcat -d -b radio 2>/dev/null | grep -aE "SetVoiceDomainSetting|VOICE_DOMAIN" | tail -4 | cut -c1-175
echo "===ATCI==="
$S logcat -d -b radio 2>/dev/null | grep -aiE "atci|CEVDP" | tail -8 | cut -c1-175
echo "===RILD-OEM==="
$S logcat -d -b radio 2>/dev/null | grep -aE "RmcOem|RmcCC" | tail -8 | cut -c1-175
echo "===CIREPI==="
$S logcat -d -b radio 2>/dev/null | grep -aE "CIREPI|KEY_VOPS" | tail -4 | cut -c1-165
echo "===EREG==="
$S logcat -d -b radio 2>/dev/null | grep -a "mMdEreg" | tail -2 | cut -c1-165
echo "===EIMSREG==="
$S logcat -d -b radio 2>/dev/null | grep -aE "EIMSREG|EMDSTATUS" | tail -8 | cut -c1-165
echo "===MMTEL==="
$S shell 'dumpsys activity service com.android.phone | grep -m2 "IMS features registration state"'
echo "===VOPS==="
$S shell 'dumpsys telephony.registry | grep -m1 -oE "mVopsSupport = [0-9] mEmc"'
