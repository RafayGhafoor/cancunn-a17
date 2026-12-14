#!/bin/bash
S="adb -s ${ANDROID_SERIAL:?set ANDROID_SERIAL}"
$S shell 'setprop persist.vendor.service.atci_urc.enable 0' 2>/dev/null
echo "=== trigger VDP (broadcast) ==="
$S shell 'am broadcast -a android.telephony.action.CARRIER_CONFIG_CHANGED --ei phone 0 --ei subId 8' >/dev/null 2>&1
sleep 5
$S logcat -c -b radio 2>/dev/null
echo "=== force fresh attach (airplane cycle) ==="
$S shell 'cmd connectivity airplane-mode enable' >/dev/null 2>&1
sleep 12
$S shell 'cmd connectivity airplane-mode disable' >/dev/null 2>&1
sleep 60
$S logcat -d -b radio 2>/dev/null > /tmp/fresh-attach.log
echo "=== VDP BEFORE ATTACH ==="
grep -aE "SetVoiceDomainSetting|VOICE_DOMAIN|RmcCC.*53542|requestSetVoiceDomain" /tmp/fresh-attach.log | head -6 | cut -c1-165
echo "=== AT TO MODEM ==="
grep -aE "AT\+|EVDP|CEVDP|EVDCNW" /tmp/fresh-attach.log | head -10 | cut -c1-165
echo "=== CIREPI ==="
grep -aE "CIREPI|KEY_VOPS" /tmp/fresh-attach.log | head -6 | cut -c1-165
echo "=== EREG ==="
grep -a "mMdEreg" /tmp/fresh-attach.log | tail -3 | cut -c1-165
echo "=== EIMSREG ==="
grep -aE "EIMSREG|EMDSTATUS|EIMSCFG|EIMSRC" /tmp/fresh-attach.log | head -8 | cut -c1-165
echo "=== MMTEL ==="
$S shell 'dumpsys activity service com.android.phone | grep -m2 "IMS features registration state"'
echo "=== VOPS ==="
$S shell 'dumpsys telephony.registry | grep -m1 -oE "mVopsSupport = [0-9] mEmcBearerSupport = [0-9]"'
