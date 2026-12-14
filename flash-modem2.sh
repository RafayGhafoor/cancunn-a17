#!/bin/bash
# Flash patched modem from BOOTLOADER mode (fastbootd does not expose securestate).
set -uo pipefail
S=${ANDROID_SERIAL:?set ANDROID_SERIAL}
IMG=/tmp/cancunn-freedom/work/md1img_experimental_patched.signed.img
say(){ echo; echo "[$(date +%H:%M:%S)] $*"; }

say "move from fastbootd to bootloader"
timeout 60 fastboot reboot bootloader >/dev/null 2>&1
for i in $(seq 1 40); do sleep 2; fastboot devices 2>/dev/null | grep -q $S && break; done
timeout 30 fastboot getvar is-userspace 2>&1 | head -1
fastboot devices 2>/dev/null | grep -q $S || { say "ABORT: no fastboot device"; exit 3; }

say "bootloader pre-flight"
SLOT=$(timeout 60 fastboot getvar current-slot 2>&1 | grep -m1 "current-slot:" | awk '{print $2}' | tr -d '\r')
SEC=$(timeout 60 fastboot getvar securestate 2>&1 | grep -m1 "securestate:" | awk '{print $2}' | tr -d '\r')
echo "current-slot='$SLOT'  securestate='$SEC'"
case "$SEC" in
  flashing_unlocked|engineering) echo "securestate permitted: $SEC" ;;
  *) say "ABORT: securestate=$SEC not permissive"; exit 4 ;;
esac
[ "$SLOT" = "a" ] || [ "$SLOT" = "b" ] || { say "ABORT: bad slot '$SLOT'"; exit 5; }

PART="md1img_$SLOT"
say "flashing $PART <- $(basename $IMG)"
timeout 900 fastboot flash "$PART" "$IMG" 2>&1 | tail -5
say "reboot"
timeout 120 fastboot reboot 2>&1 | tail -1

for i in $(seq 1 150); do sleep 5; [ "$(adb -s $S shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && { say "BOOT-COMPLETE t=$((i*5))s"; break; }; done
sleep 40
adb -s $S root >/dev/null 2>&1; sleep 5

say "POST-FLASH"
echo "baseband : $(adb -s $S shell getprop gsm.version.baseband | tr -d '\r')"
echo "sim.state: $(adb -s $S shell getprop gsm.sim.state | tr -d '\r')"
echo "lockcount: $(adb -s $S shell getprop vendor.gsm.sim.slot.lock.device.lock.remain.count | tr -d '\r')"
echo "operator : $(adb -s $S shell getprop gsm.operator.alpha | tr -d '\r')"
echo "network  : $(adb -s $S shell getprop gsm.network.type | tr -d '\r')"
echo "IMS      : $(adb -s $S shell 'dumpsys activity service com.android.phone 2>/dev/null | grep -m1 -oE "mImsMmTelRegistrationState = [0-9]"' | tr -d '\r')"
echo "data     : $(adb -s $S shell 'dumpsys telephony.registry 2>/dev/null | grep -m1 -oE "mDataConnectionState=[-0-9]+"' | tr -d '\r')"
