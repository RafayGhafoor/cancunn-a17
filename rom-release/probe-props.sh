#!/bin/bash
S="adb -s ${ANDROID_SERIAL:?set ANDROID_SERIAL}"
echo "===REBOOTING==="
$S reboot
for i in $(seq 1 60); do sleep 5; $S get-state >/dev/null 2>&1 && break; done
for i in $(seq 1 60); do sleep 5; bc=$($S shell getprop sys.boot_completed 2>/dev/null | tr -d '\r'); [ "$bc" = "1" ] && break; done
echo "boot done t=$(( i * 5 ))s"
sleep 90
$S root >/dev/null 2>&1; sleep 3
$S logcat -c -b radio 2>/dev/null
$S shell 'cmd connectivity airplane-mode enable' >/dev/null 2>&1
sleep 10
$S shell 'cmd connectivity airplane-mode disable' >/dev/null 2>&1
sleep 50
echo "===PROPS-SURVIVED==="
$S shell 'getprop persist.dbg.volte_avail_ovr; getprop persist.vendor.mtk_dynamic_ims_switch; getprop persist.vendor.volte_support; getprop persist.vendor.mtk.wfc.enable'
echo "===EIMSCFG==="
$S logcat -d -b radio 2>/dev/null | grep -aE "triggerImsCfg|EIMSCFG|triggerSendCfg" | tail -6 | cut -c1-165
echo "===CIREPI/VOPS==="
$S logcat -d -b radio 2>/dev/null | grep -aE "CIREPI|KEY_VOPS|VOPS_IND" | tail -4 | cut -c1-165
echo "===EREG==="
$S logcat -d -b radio 2>/dev/null | grep -a "mMdEreg" | tail -2 | cut -c1-165
echo "===EIMSREG==="
$S logcat -d -b radio 2>/dev/null | grep -aE "EIMSREG|EMDSTATUS" | tail -6 | cut -c1-165
echo "===MMTEL==="
$S shell 'dumpsys activity service com.android.phone | grep -m2 "IMS features registration state"'
echo "===EVDP==="
$S logcat -d -b radio 2>/dev/null | grep -aiE "CEVDP|EVDP" | tail -4 | cut -c1-165
