#!/bin/bash
set -uo pipefail
B=/Users/emumba/moto-backups/cancunn-20261124-002752
P=/Users/emumba/moto-backups/cancunn-preflash-20261129-154526
S=${ANDROID_SERIAL:?set ANDROID_SERIAL}

echo "=== reboot to bootloader ==="
adb -s $S reboot bootloader 2>/dev/null
for i in $(seq 1 40); do sleep 2; fastboot devices | grep -q $S && { echo "bootloader up"; break; }; done

echo "=== set active slot b ==="
fastboot --set-active=b 2>&1 | tail -1

echo "=== flash super (7.18 GB) ==="
fastboot flash super "$B/super.img" 2>&1 | tail -3

echo "=== flash boot_b ==="
fastboot flash boot "$B/boot_b.img" 2>&1 | tail -2

echo "=== flash dtbo_b ==="
fastboot flash dtbo "$B/dtbo_b.img" 2>&1 | tail -2

echo "=== flash vendor_boot_b (stock, preflash) ==="
fastboot flash vendor_boot "$P/vendor_boot_b.img" 2>&1 | tail -2

echo "=== flash vbmeta_b ==="
fastboot flash vbmeta "$B/vbmeta_b.img" 2>&1 | tail -2

echo "=== flash vbmeta_system_b ==="
fastboot flash vbmeta_system "$B/vbmeta_system_b.img" 2>&1 | tail -2

echo "=== reboot ==="
fastboot reboot 2>&1 | tail -1

echo "=== wait for boot (up to 12 min) ==="
for i in $(seq 1 144); do
  sleep 5
  bc=$(adb -s $S shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')
  if [ "$bc" = "1" ]; then echo "BOOT-COMPLETE t=$(( i * 5 ))s"; break; fi
  [ $(( i % 12 )) -eq 0 ] && echo "waiting t=$(( i * 5 ))s"
done
echo "=== IDENTITY ==="
adb -s $S shell 'getprop ro.build.version.release; getprop ro.system.build.fingerprint; getprop ro.build.version.sdk' 2>/dev/null
