#!/bin/bash
set -uo pipefail
S=${ANDROID_SERIAL:?set ANDROID_SERIAL}
say(){ echo "[$(date +%H:%M:%S)] $*"; }

say "root"
adb -s $S root >/dev/null 2>&1; sleep 6
adb -s $S shell id | tr -d '\r' | cut -c1-20

say "stop telephony + delete corrupted telephony DBs"
adb -s $S shell 'am force-stop com.android.providers.telephony 2>/dev/null; am force-stop com.android.phone 2>/dev/null'
adb -s $S shell 'ls -la /data/user_de/0/com.android.providers.telephony/databases/ 2>/dev/null'
adb -s $S shell 'rm -f /data/user_de/0/com.android.providers.telephony/databases/telephony.db* /data/user_de/0/com.android.providers.telephony/databases/*-journal /data/user_de/0/com.android.providers.telephony/databases/*-wal /data/user_de/0/com.android.providers.telephony/databases/*-shm; echo deleted'
adb -s $S shell 'ls /data/user_de/0/com.android.providers.telephony/databases/ 2>/dev/null | head -5'

say "reboot to rebuild"
adb -s $S reboot
for i in $(seq 1 120); do sleep 5; [ "$(adb -s $S shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && { say "booted t=$(( i * 5 ))s"; break; }; done
sleep 60
adb -s $S root >/dev/null 2>&1; sleep 6

say "=== active sub ==="
adb -s $S shell 'dumpsys isub 2>/dev/null | grep -m1 -oE "Logical SIM slot 0: subId=[0-9]+"'
say "=== APN rows for 41001 ==="
adb -s $S shell 'content query --uri content://telephony/carriers --projection name,apn,type,numeric 2>/dev/null | grep -c "numeric=41001"'
say "=== data settings ==="
sub=$(adb -s $S shell 'dumpsys isub 2>/dev/null | grep -m1 -oE "subId=[0-9]+"' | cut -d= -f2 | tr -d '\r')
say "sub=$sub"
adb -s $S shell "settings put global multi_sim_data_call $sub; settings put global mobile_data 1; settings put global mobile_data$sub 1; svc data enable; echo set"
sleep 40
say "=== DATA ==="
adb -s $S shell 'dumpsys connectivity 2>/dev/null | grep -m1 -oE "ni\{MOBILE\[[A-Z]+\] [A-Z]+\}( extra: [^}]{0,40})?"'
adb -s $S shell 'dumpsys telephony.registry 2>/dev/null | grep -m1 -oE "mDataConnectionState=[-0-9]+"'
say "=== IMS ==="
adb -s $S shell 'getprop vendor.ims.eims.pdn.info'
adb -s $S shell 'dumpsys activity service com.android.phone 2>/dev/null | grep -m2 -E "mImsMmTelRegistrationState|mImsDataNetworkState="' | cut -c1-130
say "=== EIMSREG URC ==="
adb -s $S logcat -d -b radio 2>/dev/null | grep -acE "EIMSREG"
