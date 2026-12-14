#!/bin/bash
S="adb -s ${ANDROID_SERIAL:?set ANDROID_SERIAL}"
# restart telephony so the new WFC mode is read, keep Wi-Fi up
$S shell 'pkill -f com.android.phone' 2>/dev/null
sleep 20
echo "=== WFC MODE ==="
$S shell 'dumpsys isub 2>/dev/null | grep -m1 -oE "wifiCallingMode=[A-Z_]+"'
echo "=== WIFI ==="
$S shell 'cmd wifi status 2>/dev/null | grep -m1 -oE "connected to \"[^\"]+\""'
sleep 45
echo "=== IMS OVER WLAN ==="
$S shell 'dumpsys telephony.registry 2>/dev/null | grep -oE "domain=PS transportType=WLAN registrationState=[A-Z]+" | head -3'
echo "=== IMS REG ==="
$S shell 'dumpsys activity service com.android.phone | grep -m2 "IMS features registration state"'
echo "=== IWLAN LOG ==="
$S logcat -d -b radio 2>/dev/null | grep -aiE "iwlan|wlan.*ims|epdg|EIMSREG" | tail -8 | cut -c1-165
echo "=== VOPS/CIREPI ==="
$S logcat -d -b radio 2>/dev/null | grep -aE "CIREPI" | tail -3 | cut -c1-150
