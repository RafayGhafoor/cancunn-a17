#!/bin/bash
S="adb -s ${ANDROID_SERIAL:?set ANDROID_SERIAL}"
$S logcat -c -b radio 2>/dev/null; $S logcat -c 2>/dev/null
$S shell 'cmd connectivity airplane-mode enable' >/dev/null 2>&1
sleep 12
$S shell 'cmd connectivity airplane-mode disable' >/dev/null 2>&1
sleep 90
echo "===IMS-RIL-EXCHANGE==="
$S logcat -d -b radio 2>/dev/null | grep -aiE "IMS_RILA|IMSRILRequest|ImsBaseCommands|RmcIms|RtcIms" | tail -60 | cut -c1-185
echo "===EIMSREG-MODEM==="
$S logcat -d -b radio 2>/dev/null | grep -aE "EIMSREG|EEM|EMDSTATUS|ims_reg|IMS_REG" | tail -10 | cut -c1-185
echo "===DNC-IMS-REQUEST==="
$S logcat -d -b all 2>/dev/null | grep -aE "DNC-0|DataNetworkController" | grep -aiE "ims|mmtel|request|evaluat|disallow" | tail -25 | cut -c1-185
echo "===IMS-ENABLEMENT==="
$S logcat -d -b all 2>/dev/null | grep -aE "ImsEnablementTracker|MtkDynamicImsService|MtkMmTelFeature|MtkImsRegistration" | tail -25 | cut -c1-185
