#!/bin/bash
# Flash the patched modem to the ACTIVE slot only, with pre-flight checks and verification.
set -uo pipefail
S=${ANDROID_SERIAL:?set ANDROID_SERIAL}
IMG=/tmp/cancunn-freedom/work/md1img_experimental_patched.signed.img
STOCK=/Users/emumba/moto-backups/modem-preims/md1img_b.img
say(){ echo; echo "[$(date +%H:%M:%S)] $*"; }

echo "patched: $(shasum -a 256 "$IMG" | cut -c1-16)  $(stat -f %z "$IMG") bytes"
echo "stock  : $(shasum -a 256 "$STOCK" | cut -c1-16)  $(stat -f %z "$STOCK") bytes"

adb -s $S root >/dev/null 2>&1; sleep 4
say "pre-flight (ADB)"
adb -s $S shell 'getprop ro.boot.slot_suffix; getprop gsm.version.baseband; getprop gsm.sim.state' | tr -d '\r'
say "IMS before"
adb -s $S shell 'dumpsys activity service com.android.phone 2>/dev/null | grep -m1 -oE "mImsMmTelRegistrationState = [0-9]"' | tr -d '\r'

say "reboot to fastboot"
adb -s $S reboot fastboot >/dev/null 2>&1
for i in $(seq 1 40); do sleep 3; fastboot devices 2>/dev/null | grep -q $S && break; done
fastboot devices 2>/dev/null | grep -q $S || { say "ABORT: no fastboot device"; exit 3; }

say "pre-flight (fastboot)"
SLOT=$(timeout 60 fastboot getvar current-slot 2>&1 | head -1 | tr -d '\r' | awk '{print $2}')
SEC=$(timeout 60 fastboot getvar securestate 2>&1 | head -1 | tr -d '\r' | awk '{print $2}')
echo "current-slot=$SLOT  securestate=$SEC"
[ "$SEC" = "flashing_unlocked" ] || { say "ABORT: bootloader not unlocked"; exit 4; }
[ -n "$SLOT" ] || { say "ABORT: cannot determine slot"; exit 5; }
PART="md1img_$SLOT"
say "flashing $PART only"
timeout 600 fastboot flash "$PART" "$IMG" 2>&1 | tail -4
say "reboot"
timeout 120 fastboot reboot 2>&1 | tail -1

for i in $(seq 1 150); do sleep 5; [ "$(adb -s $S shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && { say "BOOT-COMPLETE t=$((i*5))s"; break; }; done
sleep 40
adb -s $S root >/dev/null 2>&1; sleep 5

say "POST-FLASH CHECKS"
echo "baseband : $(adb -s $S shell getprop gsm.version.baseband | tr -d '\r')"
echo "sim.state: $(adb -s $S shell getprop gsm.sim.state | tr -d '\r')"
echo "lockcount: $(adb -s $S shell getprop vendor.gsm.sim.slot.lock.device.lock.remain.count | tr -d '\r')"
echo "operator : $(adb -s $S shell getprop gsm.operator.alpha | tr -d '\r')"
echo "network  : $(adb -s $S shell getprop gsm.network.type | tr -d '\r')"
echo "IMS      : $(adb -s $S shell 'dumpsys activity service com.android.phone 2>/dev/null | grep -m1 -oE "mImsMmTelRegistrationState = [0-9]"' | tr -d '\r')"
echo "data     : $(adb -s $S shell 'dumpsys telephony.registry 2>/dev/null | grep -m1 -oE "mDataConnectionState=[-0-9]+"' | tr -d '\r')"
