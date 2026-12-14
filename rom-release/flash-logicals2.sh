#!/bin/bash
# Rebuild super logicals at our sizes with per-command timeouts (USB here is flaky).
cd /Users/emumba/Downloads/projects/moto-g-power-2024/rom-release || exit 1
S=${ANDROID_SERIAL:?set ANDROID_SERIAL}
FB="timeout 90 fastboot"
NAMES="system system_ext product vendor vendor_dlkm"

say(){ echo "[$(date +%H:%M:%S)] $*"; }

if ! fastboot devices 2>/dev/null | grep -q $S; then say "ABORT: no fastboot device"; exit 3; fi
say "device present"

say "current-slot: $($FB getvar current-slot 2>&1 | head -1)"

say "--- deleting slot a ---"
for n in $NAMES; do
  say "delete ${n}_a"
  $FB delete-logical-partition "${n}_a" 2>&1 | grep -E "Deleting|FAILED|Finished|error" | head -2
done

say "--- deleting slot b ---"
for n in $NAMES; do
  say "delete ${n}_b"
  $FB delete-logical-partition "${n}_b" 2>&1 | grep -E "Deleting|FAILED|Finished|error" | head -2
done

say "--- creating slot b at image sizes ---"
for n in $NAMES; do
  case $n in
    system) f=restore-system.img;; system_ext) f=systemext-vdp.img;;
    product) f=product-restore.img;; vendor) f=restore-vendor.img;;
    vendor_dlkm) f=restore-vendor_dlkm.img;;
  esac
  sz=$(stat -f %z "$f")
  say "create ${n}_b $sz"
  $FB create-logical-partition "${n}_b" "$sz" 2>&1 | grep -E "Creating|FAILED|Finished|error" | head -2
done

say "--- flashing ---"
for n in $NAMES; do
  case $n in
    system) f=restore-system.img;; system_ext) f=systemext-vdp.img;;
    product) f=product-restore.img;; vendor) f=restore-vendor.img;;
    vendor_dlkm) f=restore-vendor_dlkm.img;;
  esac
  say "flash $n <- $f"
  $FB flash "$n" "$f" 2>&1 | grep -E "Sending|Writing|FAILED|Finished|error" | tail -3
done

say "--- reboot ---"
$FB reboot 2>&1 | tail -1
say "waiting for boot"
for i in $(seq 1 180); do
  sleep 5
  bc=$(adb -s $S shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')
  [ "$bc" = "1" ] && { say "BOOT-COMPLETE t=$(( i * 5 ))s"; break; }
  [ $(( i % 12 )) -eq 0 ] && say "still waiting t=$(( i * 5 ))s"
done
say "identity: $(adb -s $S shell 'getprop ro.build.version.release; getprop ro.system.build.fingerprint' 2>/dev/null | tr '\n' ' ')"
