#!/bin/bash
set -uo pipefail
cd /Users/emumba/Downloads/projects/moto-g-power-2024/rom-release
S=${ANDROID_SERIAL:?set ANDROID_SERIAL}

echo "=== reboot to bootloader ==="
adb -s $S reboot bootloader 2>/dev/null
ok=0
for i in $(seq 1 40); do sleep 2; fastboot devices | grep -q $S && { echo "bootloader up"; ok=1; break; }; done
[ "$ok" = "1" ] || { echo "ABORT: fastboot device not found"; exit 3; }

echo "=== bootloader partitions ==="
for pair in "boot restore-boot.img" "dtbo restore-dtbo.img" "vendor_boot restore-vendor_boot.img" "vbmeta restore-vbmeta.img" "vbmeta_system restore-vbmeta_system.img"; do
  set -- $pair
  echo "--> $1"
  fastboot flash "$1" "$2" 2>&1 | tail -2
done

echo "=== into fastbootd for logical partitions ==="
fastboot reboot fastboot 2>&1 | tail -1
ok2=0
for i in $(seq 1 60); do sleep 2; fastboot devices | grep -q $S && { echo "fastbootd up"; ok2=1; break; }; done
[ "$ok2" = "1" ] || { echo "ABORT: fastbootd not found"; exit 3; }

for pair in "system restore-system.img" "system_ext systemext-vdp.img" "product product-restore.img" "vendor restore-vendor.img" "vendor_dlkm restore-vendor_dlkm.img"; do
  set -- $pair
  echo "--> $1 ($(ls -la "$2" | awk '{print $5}') bytes)"
  fastboot flash "$1" "$2" 2>&1 | tail -2
done

echo "=== reboot ==="
fastboot reboot 2>&1 | tail -1
echo "=== wait for boot ==="
for i in $(seq 1 180); do
  sleep 5
  bc=$(adb -s $S shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')
  if [ "$bc" = "1" ]; then echo "BOOT-COMPLETE t=$(( i * 5 ))s"; break; fi
  [ $(( i % 12 )) -eq 0 ] && echo "waiting t=$(( i * 5 ))s"
done
echo "=== identity ==="
adb -s $S shell 'getprop ro.build.version.release; getprop ro.system.build.fingerprint' 2>/dev/null
