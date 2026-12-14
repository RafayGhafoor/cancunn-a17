#!/bin/bash
# Rebuild super's logical layout at OUR image sizes, then flash.
set -uo pipefail
cd /Users/emumba/Downloads/projects/moto-g-power-2024/rom-release
S=${ANDROID_SERIAL:?set ANDROID_SERIAL}

declare -a NAMES=(system system_ext product vendor vendor_dlkm)
declare -a FILES=(restore-system.img systemext-vdp.img product-restore.img restore-vendor.img restore-vendor_dlkm.img)

echo "=== ensure fastbootd ==="
if ! fastboot devices 2>/dev/null | grep -q $S; then
  echo "ABORT: no fastboot device"; exit 3
fi

echo "=== free space: delete slot a and slot b logicals ==="
for n in "${NAMES[@]}"; do
  for s in a b; do
    fastboot delete-logical-partition "${n}_${s}" 2>&1 | tail -1 | sed "s/^/  ${n}_${s}: /"
  done
done

echo "=== create slot b logicals at exact image sizes ==="
for idx in "${!NAMES[@]}"; do
  n="${NAMES[$idx]}"; f="${FILES[$idx]}"
  sz=$(stat -f %z "$f")
  echo "  ${n}_b -> $sz bytes"
  fastboot create-logical-partition "${n}_b" "$sz" 2>&1 | tail -1 | sed 's/^/    /'
done

echo "=== flash ==="
for idx in "${!NAMES[@]}"; do
  n="${NAMES[$idx]}"; f="${FILES[$idx]}"
  echo "--> $n ($f)"
  fastboot flash "$n" "$f" 2>&1 | tail -2 | sed 's/^/    /'
done

echo "=== reboot ==="
fastboot reboot 2>&1 | tail -1

echo "=== wait for boot (up to 15 min) ==="
for i in $(seq 1 180); do
  sleep 5
  bc=$(adb -s $S shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')
  if [ "$bc" = "1" ]; then echo "BOOT-COMPLETE t=$(( i * 5 ))s"; break; fi
  [ $(( i % 12 )) -eq 0 ] && echo "waiting t=$(( i * 5 ))s"
done
echo "=== identity ==="
adb -s $S shell 'getprop ro.build.version.release; getprop ro.system.build.fingerprint' 2>/dev/null
