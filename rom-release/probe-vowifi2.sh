#!/bin/bash
S="adb -s ${ANDROID_SERIAL:?set ANDROID_SERIAL}"
$S logcat -c -b radio 2>/dev/null
$S logcat -c 2>/dev/null
$S shell 'pkill -f com.android.phone' 2>/dev/null
sleep 75
echo "=== EPDG/IKE/IPSEC ==="
$S logcat -d -b radio 2>/dev/null | grep -aiE "epdg|ikev2|ipsec|swm" | head -10 | cut -c1-170
echo "=== WLAN IMS REG ==="
$S shell 'dumpsys telephony.registry 2>/dev/null | grep -oE "transportType=WLAN registrationState=[A-Z]+" | head -3'
echo "=== MMTEL ==="
$S shell 'dumpsys activity service com.android.phone | grep -m2 "IMS features registration state"'
echo "=== WFC STATE ==="
$S shell 'dumpsys telephony.registry 2>/dev/null | grep -m2 -oiE "mIsIwlanPreferred=[a-z]+|isWifiCallingEnabled=[a-z]+"'
echo "=== IMS SERVICE LOG (wfc) ==="
$S logcat -d 2>/dev/null | grep -aiE "wfc|WifiCalling|IWLAN|epdg" | grep -av "adbd" | head -12 | cut -c1-170
echo "=== IMS PDN OVER WLAN ==="
$S logcat -d -b radio 2>/dev/null | grep -aiE "setupDataCall|SETUP_DATA" | tail -6 | cut -c1-170
