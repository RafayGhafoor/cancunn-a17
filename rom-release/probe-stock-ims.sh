#!/bin/bash
S="adb -s ${ANDROID_SERIAL:?set ANDROID_SERIAL}"
echo "=== SIM / OPERATOR ==="
$S shell 'getprop gsm.sim.state; getprop gsm.operator.alpha' 2>/dev/null
echo "=== SERVICE STATE ==="
$S shell 'dumpsys telephony.registry 2>/dev/null' | grep -m1 -oE "mVoiceRegState=[^ ]+ .*getRilDataRadioTechnology=[0-9]+" | cut -c1-120
echo "=== VOPS ==="
$S shell 'dumpsys telephony.registry 2>/dev/null' | grep -m1 -oE "mVopsSupport = [0-9]+ mEmcBearerSupport = [0-9]+"
echo "=== CS/PS AVAILABLE SERVICES ==="
$S shell 'dumpsys telephony.registry 2>/dev/null' | grep -m2 -oE "domain=(CS|PS) transportType=WWAN registrationState=[A-Z]+ .*availableServices=\[[A-Z,]*\]" | cut -c1-160
echo "=== IMS REGISTRATION (phone) ==="
$S shell 'dumpsys activity service com.android.phone 2>/dev/null' | grep -m3 -E "IMS features registration state|mImsRegistered=|mImsDataNetworkState=|mInternetDataNetworkState=" | cut -c1-150
echo "=== CIREPI / VOPS URC ==="
$S logcat -d -b radio 2>/dev/null | grep -aE "CIREPI|KEY_VOPS" | tail -4 | cut -c1-160
echo "=== EIMSREG ==="
$S logcat -d -b radio 2>/dev/null | grep -aE "EIMSREG|EMDSTATUS" | tail -5 | cut -c1-160
echo "=== EIMSCFG ==="
$S logcat -d -b radio 2>/dev/null | grep -a "EIMSCFG" | tail -3 | cut -c1-165
echo "=== AT ERRORS (stock) ==="
$S logcat -d -b radio 2>/dev/null | grep -acE "something wrong|commandFd < 0"
echo "=== ATCEVDP / voice domain ==="
$S logcat -d -b radio 2>/dev/null | grep -aE "CEVDP|OEM_HOOK" | tail -4 | cut -c1-160
echo "=== IMS PDN ==="
$S shell 'dumpsys telephony.registry 2>/dev/null' | grep -m2 -oE "mImsDataNetworkState=[A-Z]+"
$S logcat -d -b radio 2>/dev/null | grep -aoE "\[ApnSetting\] (IMS|Jazz)[^,]*" | sort -u | head -6
echo "=== CARRIER VOLTE CFG ==="
$S shell 'dumpsys carrier_config 2>/dev/null' | grep -aE "carrier_volte_available_bool|carrier_wfc_ims_available_bool" | head -4
echo "=== EREG (modem) ==="
$S logcat -d -b radio 2>/dev/null | grep -a "mMdEreg" | tail -2 | cut -c1-160
