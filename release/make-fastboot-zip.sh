#!/bin/bash
# Build the single-file "fastboot" release package for cancunn A17.
#
# Why this exists: the OTA zip is signed with the public AOSP testkey, and stock Motorola
# recovery will not accept it, so it cannot be used for a first install. This package is the
# first-install path: one zip the user unzips and runs.
#
# Critical detail (learned the hard way on this device): stock's `super` layout is SMALLER
# than our images, so flashing fails with "Not enough space to resize partition" unless the
# slot-_a logical partitions are deleted first. The generated script handles that.
#
# Usage: ./make-fastboot-zip.sh <IMAGES-dir> <version> [out-dir]
set -euo pipefail

SRC="${1:?usage: make-fastboot-zip.sh <IMAGES-dir> <version> [out-dir]}"
VER="${2:?version required, e.g. 1.0}"
OUT="${3:-.}"
NAME="cancunn-a17-${VER}-fastboot"
STAGE=$(mktemp -d)

# Partitions in flash order. Logical ones (dynamic partitions) last.
PHYSICAL="boot dtbo vendor_boot vbmeta vbmeta_system"
LOGICAL="system system_ext product vendor vendor_dlkm"

echo "=== copying images ==="
for p in $PHYSICAL $LOGICAL; do
  [ -f "$SRC/$p.img" ] || { echo "MISSING: $SRC/$p.img" >&2; exit 1; }
  cp "$SRC/$p.img" "$STAGE/"
  printf '%-14s %12s\n' "$p" "$(stat -c %s "$SRC/$p.img")"
done

echo "=== generating SHA256SUMS.txt ==="
( cd "$STAGE" && sha256sum *.img > SHA256SUMS.txt )

echo "=== generating flash-all.sh ==="
cat > "$STAGE/flash-all.sh" <<'SCRIPT'
#!/bin/bash
# cancunn A17 — fastboot install script.
# Requires: unlocked bootloader, fastboot + adb on PATH, device connected by USB.
set -uo pipefail
cd "$(dirname "$0")" || exit 1

say(){ echo; echo "== $* =="; }

say "verifying checksums"
sha256sum -c SHA256SUMS.txt || { echo "CHECKSUM FAILED - aborting"; exit 1; }

say "waiting for device in bootloader"
adb reboot bootloader 2>/dev/null
for i in $(seq 1 40); do sleep 2; fastboot devices | grep -q . && break; done
fastboot devices | grep -q . || { echo "no fastboot device"; exit 1; }

# securestate: retail = flashing_unlocked, engineering units = engineering. Both are usable.
say "device state"
fastboot getvar current-slot 2>&1 | head -1
fastboot getvar securestate 2>&1 | head -1

# Modem/preloader/lk/seccfg/nvram are deliberately NEVER touched by this script.

say "flashing physical partitions (both slots get boot-critical images via current slot)"
for p in boot dtbo vendor_boot vbmeta vbmeta_system; do
  echo "-- $p"
  fastboot flash "$p" "$p.img" || { echo "FAILED: $p"; exit 1; }
done

say "entering fastbootd for logical partitions"
fastboot reboot fastboot
sleep 8
for i in $(seq 1 40); do sleep 2; fastboot devices | grep -q . && break; done

# Free space: stock's super layout is too small for our images, so drop the other slot's
# logical partitions before recreating slot _b at our exact sizes.
say "freeing space (deleting slot _a logical partitions)"
for p in system system_ext product vendor vendor_dlkm; do
  fastboot delete-logical-partition "${p}_a" 2>/dev/null
done
for p in system system_ext product vendor vendor_dlkm; do
  fastboot delete-logical-partition "${p}_b" 2>/dev/null
done

say "recreating logical partitions at image sizes and flashing"
for p in system system_ext product vendor vendor_dlkm; do
  size=$(stat -c %s "$p.img")
  echo "-- $p ($size bytes)"
  fastboot delete-logical-partition "${p}_b" 2>/dev/null
  fastboot create-logical-partition "${p}_b" "$size" || { echo "FAILED create $p"; exit 1; }
  fastboot flash "$p" "$p.img" || { echo "FAILED flash $p"; exit 1; }
done

say "done - rebooting"
fastboot reboot
echo
echo "First boot takes 1-2 minutes. If userdata came from a different Android version,"
echo "a data wipe may be required (bootloader: fastboot -w)."
SCRIPT
chmod +x "$STAGE/flash-all.sh"

echo "=== generating README.txt ==="
cat > "$STAGE/README.txt" <<README
cancunn A17 — Moto G Power 5G (2024) / XT2415V
Version: ${VER}

INSTALL
  1. Unlock the bootloader (Motorola unlock code).
  2. Install adb + fastboot on your computer.
  3. Connect the phone, enable USB debugging, accept the prompt.
  4. Run:  ./flash-all.sh     (Linux / macOS)
  5. First boot takes 1-2 minutes.

NOTES
  - Do NOT run this with a locked bootloader.
  - The script never touches preloader, lk, seccfg, nvram or nvdata.
  - If flashing fails with "Not enough space to resize partition", make sure you are in
    fastbootd (the script handles this) and that no stale logical partitions remain.
  - Reverting to stock requires Motorola's firmware package; keep a backup.

KNOWN ISSUES
  - 5G needs carrier 5G coverage (the modem is ENDC-capable but coverage dependent).
  - Kernel: proactive compaction is disabled to avoid a vendor kernel panic
    (isolate_migratepages_block in kcompactd). Stock A15 shares this kernel bug.
  - ROM is signed with the public AOSP testkey.
README

echo "=== packing ==="
mkdir -p "$OUT"
( cd "$STAGE/.." && zip -qr9 "$OUT/${NAME}.zip" "$(basename "$STAGE")" ) 2>/dev/null || {
  # zip name should be the package name; restage under the proper name
  mv "$STAGE" "$(dirname "$STAGE")/$NAME"
  ( cd "$(dirname "$STAGE")" && zip -qr9 "$OUT/${NAME}.zip" "$NAME" )
}
rm -rf "$STAGE" "$(dirname "$STAGE")/$NAME" 2>/dev/null || true

echo
echo "=== result ==="
ls -la "$OUT/${NAME}.zip"
sha256sum "$OUT/${NAME}.zip"
echo
echo "Upload with: release/upload-sf.sh <dir-with-zip>"
