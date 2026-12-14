#!/bin/bash
S="adb -s ${ANDROID_SERIAL:?set ANDROID_SERIAL}"
$S logcat -c -b radio 2>/dev/null
$S shell 'cmd connectivity airplane-mode enable' >/dev/null 2>&1
sleep 12
$S shell 'cmd connectivity airplane-mode disable' >/dev/null 2>&1
sleep 80

echo "===VOICE-DOMAIN-IN-ATTACH==="
$S logcat -d -b radio 2>/dev/null | grep -iE "voice.?domain|IMS_VOICE|voice_domain" | tail -6 | cut -c1-180
echo "===IMS-PDN-SETUP==="
$S logcat -d -b radio 2>/dev/null | grep -iE "setupDataCall|SETUP_DATA_CALL|SETUP_DATA" | grep -i "ims" | tail -4 | cut -c1-180
echo "===EIMSREG==="
$S logcat -d -b radio 2>/dev/null | grep -iE "EIMSREG|EIMSCFG|EIMSRC" | tail -8 | cut -c1-180
echo "===EREG-AFTER==="
$S logcat -d -b radio 2>/dev/null | grep "mMdEreg" | tail -2 | cut -c1-200
echo "===IMS-STATE==="
$S shell 'dumpsys activity service com.android.phone | grep -E "IMS features registration state" | head -2'
echo "===RIL-SETUP-LINES==="
$S logcat -d -b radio 2>/dev/null | grep -E "RILJ.*setupDataCall|RILJ.*SetupDataCall|dataCallListChanged" | tail -5 | cut -c1-170
