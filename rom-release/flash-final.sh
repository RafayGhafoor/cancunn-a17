#!/bin/bash
# Flash the SEALED VoLTE build to slot _b. Aborts on device loss; per-command timeouts.
set -uo pipefail
cd /Users/emumba/Downloads/projects/moto-g-power-2024/rom-release || exit 1
S=${ANDROID_SERIAL:?set ANDROID_SERIAL}
FB="timeout 120 fastboot"
say(){ echo "[$(date +%H:%M:%S)] $*"; }

need_dev(){ fastboot devices 2>/dev/null | grep -q $S || { say "ABORT: fastboot device lost"; exit 3; }; }

say "reboot to fastbootd"
adb -s $S reboot fastboot >/dev/null 2>&1
for i in $(seq 1 40); do sleep 3; fastboot devices 2>/dev/null | grep -q $S && break; done
need_dev
say "in fastbootd; current-slot=$($FB getvar current-slot 2>&1 | head -1 | tr -d '\r')"

# vendor image grew: recreate vendor_b at the new exact size
say "resize vendor_b -> 1094414336"
$FB delete-logical-partition vendor_b 2>&1 | grep -E "Deleting|FAILED" | head -2
need_dev
$FB create-logical-partition vendor_b 1094414336 2>&1 | grep -E "Creating|FAILED" | head -2
need_dev

for n in system system_ext vendor; do
  f="restore-$n.img"
  sz=$(stat -f %z "$f")
  say "flash $n <- $f ($sz)"
  out=$($FB flash "$n" "$f" 2>&1)
  echo "$out" | grep -E "FAILED|error|Finished" | tail -2
  echo "$out" | grep -q "FAILED" && { say "FLASH FAILED for $n"; exit 4; }
  need_dev
done

say "reboot"
$FB reboot 2>&1 | tail -1
for i in $(seq 1 150); do sleep 5; [ "$(adb -s $S shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && { say "BOOT-COMPLETE t=$(( i*5 ))s"; break; }; done
sleep 70
adb -s $S root >/dev/null 2>&1; sleep 6

say "=== identity ==="
adb -s $S shell 'getprop ro.build.version.release; getprop ro.system.build.fingerprint' | tr '\n' ' '; echo
say "=== props baked in? ==="
adb -s $S shell 'getprop persist.vendor.mtk.volte.enable; getprop persist.vendor.mtk.vilte.enable; getprop persist.vendor.mtk.viwifi.enable; getprop persist.vendor.mtk_dynamic_ims_switch' | tr '\n' ' '; echo
say "=== atci lib present? ==="
adb -s $S shell 'ls -la /vendor/lib64/vendor.mediatek.hardware.atci@1.0.so 2>/dev/null | awk "{print \$5}"'
say "=== CarrierConfig is AOSP? ==="
adb -s $S shell 'sha256sum /system_ext/priv-app/CarrierConfig/CarrierConfig.apk 2>/dev/null | cut -c1-12'
say "=== carrier config applied ==="
adb -s $S shell 'dumpsys activity service com.android.phone 2>/dev/null | grep -m1 -oE "isConfigCarrierSpecific=[a-z]+"'
say "=== DATA ==="
adb -s $S shell 'dumpsys telephony.registry 2>/dev/null | grep -m1 -oE "mDataConnectionState=[-0-9]+"'
adb -s $S shell 'ip addr show 2>/dev/null | grep -m1 -oE "inet 10\.[0-9.]+"'
say "=== IMS ==="
adb -s $S shell 'dumpsys activity service com.android.phone 2>/dev/null | grep -m2 -E "mImsMmTelRegistrationState|mImsDataNetworkState="' | cut -c1-100
say "=== INTERNET ==="
adb -s $S shell 'ping -c 2 -W 3 8.8.8.8 2>&1 | tail -2 | head -1'
