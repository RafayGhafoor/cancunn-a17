# cancunn-a17

Android 17 (AOSP / PixelOS seventeen) for the **Moto G Power 5G (2024)** — `cancunn` / `XT2415V`.

This repository is the project home: build notes, research, release tooling and documentation.
The device tree lives in [`android_device_motorola_cancunn`](https://github.com/RafayGhafoor/android_device_motorola_cancunn).

> **Early build.** Boots, VoLTE works, VoWiFi works, mobile data works, sensors/camera/audio
> are healthy. **SMS does not work yet.** Details below — no surprises, no marketing.

---

## Status

### Working (verified on device)

| Feature | How it was verified |
|---|---|
| Boot | 40–55 s cold boot; userdata preserved across stock → A17 |
| **VoLTE** | `mImsMmTelRegistrationState = 2`; a real call stays on LTE |
| **VoWiFi** | Registered with **cellular powered off**: `airplane=1`, `mDataRegState=3(POWER_OFF)`, `isOnWfc=true` — the only possible transport is Wi-Fi |
| Mobile data | `10.x.x.x` on `ccmni0`, `ping 8.8.8.8` 0% loss |
| Separate IMS bearer | `ni{MOBILE[LTE] CONNECTED extra: ims}` alongside the default data APN |
| Sensors | proximity `mn78xxx_p`, light `mn78xxx_l`, accel/gyro `lsm6dso`, mag `qmc6308`, baro `bmp580`, step counter |
| Display | 1080x2400 with 120/90/60/30 Hz modes |
| Camera | 3 devices via MTK `camera.provider@2.6` |
| Audio | HAL up; earpiece + speaker |
| Wi-Fi / BT / NFC / GPS | present and functional |
| SELinux | Enforcing, zero real denials |

### Not working / limitations

| Issue | Detail |
|---|---|
| **SMS** | Modem receives MT SMS (`RtcGsmSmsCtrl: Start/Stop MT SMS ack timer`) but nothing reaches the app; the SMS DB (`sms`, `raw`, `threads`, `pending_msgs`) stays at 0 rows. Clue: `imssms.sms_over_ims_supported_rats_int_array = [3, 5]` excludes LTE (14). Under investigation. |
| **5G** | Modem is ENDC-capable; the serving cell offers no ENDC (LTE B3, EARFCN 1850, 20 MHz). Coverage-dependent, not a ROM defect. |
| **Kernel panic (mitigated)** | `isolate_migratepages_block+0x7e4`, NULL deref at `0x80`, in `kcompactd0`. Our kernel is **byte-identical to stock** (`6646abc8…`), so stock A15 shares the bug. Mitigated via `compaction_proactiveness=0` in `init.cancunn.rc`; not yet proven over a long soak. |
| **No VoLTE/VoWiFi status-bar icon** | AOSP SystemUI ships no such drawables (verified: zero `volte`/`wfc` icons in `frameworks/base`). Added Lineage-style; pending build validation. |
| **Testkey signed** | The ROM uses the public AOSP testkey, so stock recovery rejects a sideload. First install must be fastboot. |

---

## Downloads

Binaries are hosted on SourceForge (GitHub Release assets cap at 2 GB and our OTA is 2.5 GB):

**https://sourceforge.net/projects/pixelos-cancunn/files/**

| File | Use |
|---|---|
| `cancunn-a17-<ver>-fastboot.zip` | **first install** (from stock) — unzip, run `flash-all.sh` |
| `cancunn-a17-<ver>-ota.zip` | **updates** on this ROM (`adb sideload`) |
| `SHA256SUMS.txt` | verify before flashing |

> ⚠️ **SMS does not work in this build.** If you need SMS, wait for a later release.

### Install (first time, from stock)

1. Unlock the bootloader (Motorola unlock code).
2. Install `adb` + `fastboot`.
3. Enable USB debugging, accept the prompt, then:
   ```bash
   unzip cancunn-a17-<ver>-fastboot.zip
   cd cancunn-a17-<ver>
   ./flash-all.sh
   ```
4. First boot takes 1–2 minutes.

The script verifies checksums, never touches `preloader`/`lk`/`seccfg`/`nvram`/`nvdata`, and
handles the `super`-partition space problem (stock's layout is smaller than our images, so
stale logical partitions must be deleted before recreating slot `_b`).

### Update (already on this ROM)

```bash
adb reboot sideload
adb sideload cancunn-a17-<ver>-ota.zip
```

---

## Repository map

| Path | Contents |
|---|---|
| `RELEASE-PLAN.md` | Full release plan: manifest, install steps, licensing, roadmap gate, XDA outline |
| `ims-baseline/` | IMS research: `STOCK-A15-baseline.log`, `FINDINGS.md`, `VOLTE-FIX.md`, `VOWIFI-NOTES.md`, `HW-BRINGUP.md`, `MODEM-SIMLOCK.md` |
| `patches/ims-volte/` | Patched `ImsService` smali that drives the stock `AT+CEVDP` voice-domain command |
| `rom-overlays/lockscreen-timeout/` | RRO fixing the lock screen blanking after 10 s |
| `release/` | `upload-sf.sh` (SourceForge) and `make-fastboot-zip.sh` |
| `probes/` | Device diagnostic scripts (hardware sweep, A/B display tests) |
| `rom-runner.py`, `rom-preflight.py` | Reproducible build runner with amendment receipts |

---

## How the hard problems were solved

The full evidence trail is in `ims-baseline/`. Summary of the four VoLTE blockers:

1. **Missing `vendor.mediatek.hardware.atci@1.0.so`** — the rild had *no AT channel* to the
   modem, so every AT command failed silently. This is why `fetch-blobs.sh` exists and why
   the file is mandatory.
2. **viLTE/VoWiFi advertised in `AT+EIMSCFG`** — made the vendor rild take a different path
   and the modem refuse IMS entirely (SMS-only attach, `stat=6`, VOPS unsupported). Clearing
   those flags made the payload match stock: `1,0,0,0,1,1`.
3. **A15 Moto CarrierConfig crashing on A17** — `BackgroundServiceStartNotAllowedException`
   meant carrier config was never applied (`carrier_config_applied_bool=false`), which set
   `DATA_CONFIG_NOT_READY` and blocked **all mobile data**, and therefore the IMS bearer.
   Replaced with AOSP `packages/apps/CarrierConfig`.
4. **No IWLAN app** — `ro.telephony.iwlan_operation_mode=AP-assisted` means the framework
   needs `com.google.android.iwlan` to build the IPsec tunnel to the ePDG. AOSP ships it in
   `packages/services/Iwlan`; adding `Iwlan` to `PRODUCT_PACKAGES` is what enabled VoWiFi.

Also fixed: lock screen blanking 10 s after wake (`config_lockScreenDisplayTimeout`, raised
via an RRO), and a Wi-Fi red herring — a router was rejecting the client
(`reason=2` 12 ms after association) while a different SSID handshook normally.

---

## Licensing

- This repository contains **no proprietary binaries**.
- The device tree ships no blobs; `fetch-blobs.sh` extracts the required AT library from
  firmware you already own.
- Motorola/MediaTek blobs and the kernel are **not redistributed**. Motorola publishes
  kernel source for this device (`MMI-V1UDS35H.26-14-6-2-*`, GPL); this project reuses the
  stock prebuilt kernel unmodified.
- The ROM is signed with the **public AOSP testkey** — anyone can produce firmware it will
  accept. Understand that implication before flashing.

---

## Credits

PixelOS, AOSP, LineageOS (reference implementations), Motorola (kernel source), and
`cancunn-freedom` by lentm88 for SIM-lock research (referenced, not bundled).
