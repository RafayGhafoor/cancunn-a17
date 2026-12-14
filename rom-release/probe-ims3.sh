#!/bin/bash
S="adb -s ${ANDROID_SERIAL:?set ANDROID_SERIAL}"
$S logcat -c -b radio 2>/dev/null
$S shell 'cmd connectivity airplane-mode enable' >/dev/null 2>&1
sleep 10
$S shell 'cmd connectivity airplane-mode disable' >/dev/null 2>&1
sleep 45
$S logcat -d -b radio 2>/dev/null > /tmp/radio-cycle.log
echo "===EIMSCFG-PUSH==="
grep -aE "triggerImsCfg|EIMSCFG" /tmp/radio-cycle.log | cut -c1-170
echo "===CIREPI/VOPS==="
grep -aE "CIREPI|KEY_VOPS|VOPS_IND" /tmp/radio-cycle.log | cut -c1-170
echo "===ATTACH/REG==="
grep -aE "RtcIms|ims_reg|EREG|mMdEreg" /tmp/radio-cycle.log | tail -8 | cut -c1-170
echo "===ATTACH-TYPE==="
grep -aiE "attach|TAU|tracking" /tmp/radio-cycle.log | grep -viE "attached|detach ok" | tail -6 | cut -c1-170
