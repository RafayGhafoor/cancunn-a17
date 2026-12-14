#!/bin/bash
S="adb -s ${ANDROID_SERIAL:?set ANDROID_SERIAL}"
for i in $(seq 1 60); do sleep 5; bc=$($S shell getprop sys.boot_completed 2>/dev/null | tr -d '\r'); [ "$bc" = "1" ] && break; done
echo "boot done i=$i (t=$(( i * 5 ))s)"
sleep 45
$S root >/dev/null 2>&1; sleep 3
echo "===PROPS==="
$S shell 'getprop persist.dbg.volte_avail_ovr; getprop persist.dbg.wfc_avail_ovr; getprop persist.vendor.mtk_dynamic_ims_switch'
echo "===VDP-RECEIVER==="
$S logcat -d -b radio 2>/dev/null | grep -aE "SetVoiceDomainSetting|VOICE_DOMAIN" | tail -6 | cut -c1-175
echo "===OEM-AT-SENT==="
$S logcat -d -b radio 2>/dev/null | grep -aiE "CEVDP|41 54 2b 43 45|invokeOemMoto|OEM_HOOK" | tail -6 | cut -c1-175
echo "===CIREPI==="
$S logcat -d -b radio 2>/dev/null | grep -aE "CIREPI|KEY_VOPS" | tail -4 | cut -c1-165
echo "===EREG==="
$S logcat -d -b radio 2>/dev/null | grep -a "mMdEreg" | tail -2 | cut -c1-165
echo "===EIMSREG==="
$S logcat -d -b radio 2>/dev/null | grep -aE "EIMSREG|EMDSTATUS" | tail -5 | cut -c1-165
echo "===MMTEL==="
$S shell 'dumpsys activity service com.android.phone | grep -m2 "IMS features registration state"'
echo "===VOPS-DUMP==="
$S shell 'dumpsys telephony.registry | grep -m1 -oE "mVopsSupport = [0-9]"'
