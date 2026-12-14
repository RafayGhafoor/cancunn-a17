#!/bin/bash
# Decisive test: revert md1img to stock, then check whether WiFi associates again.
# Wi-Fi worked at 10:21 and 13:0x (IP 192.168.5.35) and has failed since the 13:51 modem flash.
set -uo pipefail
S=${ANDROID_SERIAL:?set ANDROID_SERIAL}
STOCK=/Users/emumba/moto-backups/modem-preims/md1img_b.img
say(){ echo; echo "[$(date +%H:%M:%S)] $*"; }

echo "stock image: $(shasum -a 256 "$STOCK" | cut -c1-16)  $(stat -f %z "$STOCK") bytes"

say "reboot to bootloader"
adb -s $S reboot bootloader >/dev/null 2>&1
for i in $(seq 1 40); do sleep 2; fastboot devices 2>/dev/null | grep -q $S && break; done
fastboot devices 2>/dev/null | grep -q $S || { say "ABORT: no fastboot device"; exit 3; }
SLOT=$(timeout 60 fastboot getvar current-slot 2>&1 | grep -m1 "current-slot:" | awk '{print $2}' | tr -d '\r')
SEC=$(timeout 60 fastboot getvar securestate 2>&1 | grep -m1 "securestate:" | awk '{print $2}' | tr -d '\r')
echo "slot=$SLOT securestate=$SEC"
[ "$SLOT" = "b" ] || { say "ABORT: unexpected slot $SLOT"; exit 4; }

say "flashing stock md1img_b"
timeout 900 fastboot flash md1img_b "$STOCK" 2>&1 | tail -4
say "reboot"
timeout 120 fastboot reboot 2>&1 | tail -1

for i in $(seq 1 150); do sleep 5; [ "$(adb -s $S shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && { say "BOOT-COMPLETE t=$((i*5))s"; break; }; done
sleep 40
adb -s $S root >/dev/null 2>&1; sleep 5

say "modem identity (should be stock baseband)"
adb -s $S shell 'getprop gsm.version.baseband; getprop gsm.sim.state' | tr -d '\r'

say "WiFi test: wait for association (up to 120s)"
for i in $(seq 1 24); do
  ip=$(adb -s $S shell 'ip addr show wlan0 2>/dev/null | grep -m1 -oE "inet [0-9.]+"' 2>/dev/null | tr -d '\r')
  if [ -n "$ip" ]; then say "ASSOCIATED: $ip at t=$((i*5))s"; break; fi
  sleep 5
done
adb -s $S shell 'cmd wifi status 2>/dev/null | tail -2' | tr -d '\r'
adb -s $S shell 'ip addr show wlan0 2>/dev/null | grep -m1 "inet "' | tr -d '\r' || echo "still no IP"

say "supplicant result"
adb -s $S shell 'logcat -d 2>/dev/null' | grep -a "wpa_supplicant" | grep -aiE "Associated|DISCONNECTED|reason=|4-Way|Key negotiation" | tail -8 | cut -c1-140
