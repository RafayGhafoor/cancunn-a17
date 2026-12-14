# XDA Release Plan — cancunn A17 (Moto G Power 5G 2024 / XT2415V)

Status: **pre-release**. Do not publish until the final build is sealed and the roadmap
gate below is green.

---

## 1. Identity

| Field | Value |
|---|---|
| Device | Motorola Moto G Power 5G (2024) |
| Codename | `cancunn` |
| Model | XT2415V |
| SoC | MediaTek MT6855 (Dimensity 930) |
| Base | Android 17 (AOSP / PixelOS seventeen) |
| ROM fingerprint (boots) | `motorola/custom_cancunn/cancunn:17/CP2A.260605.016/eng.unknow:userdebug/test-keys` |
| Stock baseline | `V1UDS35H.26-14-6-10` (Android 15) |
| Kernel | 5.10.218-android12-9 — **byte-identical to stock** (`6646abc8…`) |
| Slot layout | A/B, dynamic partitions, `ota-type=AB` |

---

## 2. What is verified working (evidence-backed)

| Feature | Evidence |
|---|---|
| Boot | 40–55 s cold boot, userdata preserved across stock→A17 |
| VoLTE | `mImsMmTelRegistrationState=2`, call stays on LTE (user-confirmed) |
| VoWiFi | registered with **cellular powered off** (airplane=1, `mDataRegState=3`, `isOnWfc=true`) |
| Mobile data | `10.x.x.x` on `ccmni0`, ping 8.8.8.8 0% loss |
| Separate IMS bearer | `ni{MOBILE[LTE] CONNECTED extra: ims}` alongside default APN |
| Sensors | proximity `mn78xxx_p`, light `mn78xxx_l`, accel/gyro `lsm6dso`, mag `qmc6308`, baro `bmp580`, steps |
| Display | 1080x2400, 120/90/60/30 Hz modes |
| Camera | 3 devices, MTK provider `camera.provider@2.6` |
| Audio | HAL up, earpiece + speaker |
| Wi-Fi / BT / NFC / GPS | all present and functional |
| SELinux | Enforcing, zero real denials |
| Battery / thermal | normal (thermal status 0) |

---

## 3. Known issues (disclose honestly in the XDA post)

1. **5G not available** — modem is ENDC-capable but the serving cell offers no ENDC
   (LTE B3, EARFCN 1850, 20 MHz, ~-100 dBm). Not a ROM defect; needs 5G coverage.
2. **Kernel compaction panic (mitigated)** — `isolate_migratepages_block+0x7e4` in
   `kcompactd0`. Our kernel is byte-identical to stock, so stock A15 shares the bug.
   Mitigation ships: `compaction_proactiveness=0`, `compact_unevictable_allowed=0`
   via `/vendor/etc/init/init.cancunn.rc`. Trade-off: high-order allocations may fail
   more under long uptime. Not yet proven fixed over a soak.
3. **No VoLTE/VoWiFi status-bar icons** — AOSP/PixelOS SystemUI ships no such drawables
   (verified: zero `volte`/`wfc` icons in `frameworks/base`). Work in progress to add
   them Lineage-style.
4. **SMS under investigation** — modem receives MT SMS (`RtcGsmSmsCtrl: Start/Stop MT SMS
   ack timer`) but the SMS DB is empty. Note `sms_over_ims_supported_rats_int_array=[3,5]`
   excludes LTE (14), so IMS SMS is not used on LTE.
5. **Testkey signed** — OTA and APKs use the public AOSP testkey, not Motorola keys.
   Consequence: **stock recovery rejects a sideload**; first install must be fastboot.
6. **VoWiFi requires the IWLAN app** — included in the build (`Iwlan`), but if anything
   strips `/system_ext/priv-app/Iwlan/` VoWiFi stops working.

---

## 4. Distribution format

Single-file-per-purpose (both zips, one SourceForge release):

| File | Size | For |
|---|---|---|
| `cancunn-a17-<ver>-fastboot.zip` | ~6.4 GB | **first install** from stock (unzip + run `flash-all`) |
| `cancunn-a17-<ver>-ota.zip` | ~2.5 GB | **updates** on our ROM (`adb sideload`) |
| `SHA256SUMS.txt` | small | verify both |

Rationale: the OTA is `ota-type=AB` with only `pre-device=cancunn` as a precondition
(no `pre-build` lock), but it is **testkey-signed**, so stock recovery refuses it.
A fastboot package is therefore mandatory for first-time installs.

### Partition manifest (provisional — regenerate after the final build)

| Partition | Bytes | sha256 (16) |
|---|---|---|
| boot | 67,108,864 | 2b418dec701fbf4f |
| dtbo | 8,388,608 | 507f08022a761386 |
| vendor_boot | 67,108,864 | e0fccd969eb93279 |
| vbmeta | 4,096 | eac8357677388eb0 |
| vbmeta_system | 4,096 | 961b3e4e7855a8ce |
| system | 1,075,724,288 | 354eecd377c0fafc |
| system_ext | 727,392,256 | 4e3ab54c9f5d4781 |
| product | 2,955,681,792 | a56414eda769ddec |
| vendor | 1,094,418,432 | 5d3108314e8e5083 |
| vendor_dlkm | 38,723,584 | db34a92380406006 |

**Super partition note (critical for XDA users):** stock's `super` layout is *smaller* than
our images. Flashing fails with `Not enough space to resize partition` unless slot `_a`
logical partitions are deleted first. The flash script must handle this:

```
fastboot delete-logical-partition system_a
... (system_ext_a, product_a, vendor_a, vendor_dlkm_a)
# then recreate _b at exact image sizes, then flash
```

---

## 5. Install instructions (for the XDA post)

### From stock (first install)
1. Unlock bootloader (Motorola unlock code) — `securestate` here reports `engineering`,
   retail devices will be `flashing_unlocked`; both are permitted.
2. Boot to **bootloader** (`adb reboot bootloader`) — note `securestate` is only exposed
   there, not in fastbootd (`is-userspace: yes` hides it).
3. Unzip the fastboot package, run `./flash-all.sh` (Linux/macOS) or `flash-all.bat`.
4. First boot 1–2 minutes.

### Updates (already on our ROM)
```
adb reboot sideload
adb sideload cancunn-a17-<ver>-ota.zip
```

### Revert to stock
Flash the stock firmware with Motorola's rescue tool, or `fastboot flash` the backed-up
images. Userdata wipe may be required.

---

## 6. Sources and licensing (important)

- Our authored code + documentation: **public** (this repo).
- **Motorola proprietary blobs are NOT published.** Redistributing
  `vendor/motorola/mt6855-common/proprietary/**` is a licensing violation; instead we
  publish the amendment/patch scripts and document exactly which stock files are needed,
  with the user extracting them from their own firmware.
- Kernel: Motorola publishes `MMI-V1UDS35H.26-14-6-2-*` sources (GPL). We reuse stock
  prebuilt kernel unmodified — no GPL binaries are redistributed that aren't already in
  the stock firmware.
- Testkey disclosure: state plainly that the ROM is testkey-signed, so it accepts any
  firmware signed with the public AOSP testkey. Users should understand the security
  implication.

---

## 7. Roadmap gate before release

- [ ] Final build sealed; partition manifest regenerated with real hashes
- [ ] VoLTE/VoWiFi icons merged (or explicitly documented as not included)
- [ ] SMS root-caused and fixed (or documented as a known limitation)
- [ ] `post-build` metadata inconsistency fixed (OTA reports stock A15 fingerprint while
      the ROM boots as `custom_cancunn:17`)
- [ ] fastboot package built and **test-flashed from stock** end to end
- [ ] OTA sideload tested over our ROM
- [ ] 24 h soak with `compaction_proactiveness=0` (no panic)
- [ ] SHA256SUMS published; XDA post drafted with the disclosure section

---

## 8. XDA thread outline

1. Title + device + base + date
2. Screenshots (home, about phone, IMS status, VoWiFi while airplane mode on)
3. Features / what works
4. **Known issues** (section 3 above, verbatim — honesty is what makes a thread credible)
5. Requirements (unlocked bootloader, stock firmware baseline)
6. Install (fastboot) / Update (sideload) / Revert
7. Downloads (SourceForge link + SHA256SUMS)
8. Sources & credits (PixelOS, AOSP, Motorola kernel source, cancunn-freedom author
   credit if modem patching is discussed)
9. Changelog
10. Support notes (how to grab logs: `dmesg`, `logcat -b radio`, pstore)

---

## 9. Upload target (SourceForge)

Credentials are held at `~/.config/cancunn-release/sf.env` (mode 600, outside git).

**CONFIRMED WORKING (2026-12-14):**

| Item | Value |
|---|---|
| Project unixname | `pixelos-cancunn` |
| Project page | https://sourceforge.net/p/pixelos-cancunn |
| REST id | `6b1fec53c1c5d09f5fb9f7f7` |
| Upload user | `dubsteam@frs.sourceforge.net` |
| Destination | `/home/frs/project/pixelos-cancunn/` |
| Method | `rsync` over SSH (proven: probe file uploaded and publicly downloadable, HTTP 200) |

The SSH key `~/.ssh/id_rsa_rafayghafoor` is passphrase-protected and must be unlocked into
ssh-agent first (`ssh-add`). Note the SF username is `dubsteam`, not `rafayghafoor`.

Use `release/upload-sf.sh <dir>` to upload and auto-verify the public URLs.
