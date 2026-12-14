#!/bin/bash
# Full hardware bring-up probe for the sealed A17 build.
set -uo pipefail
S=${ANDROID_SERIAL:?set ANDROID_SERIAL}
say(){ echo; echo "===== $* ====="; }
sh_(){ adb -s $S shell "$1" 2>/dev/null | tr -d '\r'; }

adb -s $S root >/dev/null 2>&1; sleep 4

say "IDENTITY"
sh_ 'getprop ro.build.version.release; getprop ro.system.build.fingerprint; getprop ro.boot.slot_suffix'

say "SENSORS — list"
sh_ 'dumpsys sensorservice 2>/dev/null | sed -n "/Sensor List/,/^$/p" | head -40'

say "SENSORS — proximity + light live values"
sh_ 'dumpsys sensorservice 2>/dev/null | grep -iE "proximity|light|als" | head -12'

say "SENSOR HAL / service"
sh_ 'getprop | grep -iE "sensor|alsps" | head -10'

say "FINGERPRINT"
sh_ 'dumpsys fingerprint 2>/dev/null | head -12; pm list packages 2>/dev/null | grep -iE "fingerprint|biometric" | head -5'

say "CAMERA — provider + ids"
sh_ 'dumpsys media.camera 2>/dev/null | grep -iE "Camera ID|Number of camera|Device [0-9]" | head -12'
sh_ 'ls /vendor/lib64/hw/ 2>/dev/null | grep -iE "camera" | head -5'

say "AUDIO — HAL + devices"
sh_ 'dumpsys media.audio_flinger 2>/dev/null | grep -iE "^Output thread|Hal stream|Sample rate|Channel" | head -8'
sh_ 'dumpsys audio 2>/dev/null | grep -iE "Devices:|mode:|Speaker" | head -6'

say "DISPLAY — modes + refresh"
sh_ 'dumpsys display 2>/dev/null | grep -iE "mDisplayId=0|fps|refresh|DisplayMode" | head -8'
sh_ 'getprop debug.sf.use_phase_offsets_as_durations; getprop ro.surface_flinger.enable_frame_rate_override; dumpsys SurfaceFlinger 2>/dev/null | grep -m1 -iE "^Refresh|Display 0"'

say "GPS"
sh_ 'dumpsys location 2>/dev/null | grep -iE "provider|enabled|gnss" | head -8'

say "WIFI"
sh_ 'dumpsys wifi 2>/dev/null | grep -m3 -iE "Wi-Fi is|mWifiEnabled|current SSID"'

say "BLUETOOTH"
sh_ 'dumpsys bluetooth_manager 2>/dev/null | grep -m3 -iE "enabled:|state:|address"'

say "NFC"
sh_ 'dumpsys nfc 2>/dev/null | head -6; pm list packages 2>/dev/null | grep -iE "nfc" | head -3'

say "BATTERY / CHARGING"
sh_ 'dumpsys battery 2>/dev/null | grep -iE "level|status|health|AC powered|USB powered|voltage|temperature" | head -10'

say "THERMAL"
sh_ 'dumpsys thermalservice 2>/dev/null | grep -iE "status|Temperature" | head -8'

say "SELINUX"
sh_ 'getenforce; dmesg 2>/dev/null | grep -c "avc: denied"'
sh_ 'logcat -d 2>/dev/null | grep -c "avc: denied"'

say "VIBRATOR / HAPTICS"
sh_ 'dumpsys vibrator_manager 2>/dev/null | head -8'

say "TELEPHONY SUMMARY"
sh_ 'dumpsys telephony.registry 2>/dev/null | grep -m1 -oE "mVoiceRegState=[^,]+|mDataRegState=[^,]+"'
sh_ 'dumpsys activity service com.android.phone 2>/dev/null | grep -m2 -E "mImsMmTelRegistrationState|mImsDataNetworkState="'
