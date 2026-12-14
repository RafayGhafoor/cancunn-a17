#!/bin/bash
S="adb -s ${ANDROID_SERIAL:?set ANDROID_SERIAL}"
$S logcat -c -b radio 2>/dev/null
$S shell 'cmd connectivity airplane-mode enable' >/dev/null 2>&1
sleep 10
$S shell 'cmd connectivity airplane-mode disable' >/dev/null 2>&1
sleep 55
$S logcat -d -b radio 2>/dev/null > /tmp/vdp-cycle.log
echo "===CIREPI==="
grep -aE "CIREPI|KEY_VOPS" /tmp/vdp-cycle.log | tail -5 | cut -c1-160
echo "===EREG==="
grep -a "mMdEreg" /tmp/vdp-cycle.log | tail -3 | cut -c1-160
echo "===EIMSREG==="
grep -aE "EIMSREG|EMDSTATUS" /tmp/vdp-cycle.log | tail -6 | cut -c1-160
echo "===VDP==="
grep -a "VOICE_DOMAIN" /tmp/vdp-cycle.log | tail -4 | cut -c1-160
echo "===MMTEL==="
$S shell 'dumpsys activity service com.android.phone | grep -m2 "IMS features registration state"'
echo "===VOPS-DUMPSYS==="
$S shell 'dumpsys telephony.registry | grep -m1 "mVopsSupport"'
