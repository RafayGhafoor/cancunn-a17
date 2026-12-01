# Hardware bring-up findings — sealed A17 build (2026-12-01)

Device: Moto G Power 5G 2024 (`cancunn` / XT2415V), our A17 ROM, slot `_b`.

## Sensor / hardware sweep

| Subsystem | Result | Evidence |
|---|---|---|
| Proximity | PRESENT | `mn78xxx_p` type `android.sensor.proximity`, wakeUp; system_server (uid 1000) samples it at 200 ms |
| Proximity (Motorola) | PRESENT | `ProximityForCall` (`com.motorola.sensor.prox_for_call`), `ro.vendor.sensors.prox_for_call=true` |
| Light | PRESENT | `mn78xxx_l` (`android.sensor.light`), on-change |
| Accelerometer / Gyro | PRESENT | `lsm6dso_acc`, `lsm6dso_gyro` (ST) |
| Magnetometer | PRESENT | `qmc6308` (QST) |
| Barometer | PRESENT | `bmp580` (Bosch) |
| Steps | PRESENT | `step_detector`, `step_counter` |
| Sensor HAL | RUNNING | `init.svc.vendor.sensors-hal-multihal=running` (pid 1210) |
| Fingerprint | HAL ALIVE | `Fps state: 0`, `HAL deaths since last reboot: 0`, 0 prints enrolled |
| Camera | 3 DEVICES | `0/1/2` added; `android.hardware.camera.provider@2.6-impl-mediatek.so` |
| Audio | RUNNING | `AudioOut_D` 48 kHz stereo; earpiece + speaker devices present |
| Display | 120/90/60/30 | `mSupportedRefreshRates=[120.00001, 90, 60, 30]`, `renderFrameRate 120.00001` |
| GPS | PROVIDERS UP | GNSS/network/fused providers enabled |
| Wi-Fi | WORKS | connected, `192.168.5.35/24` on `wlan0` |
| Bluetooth | BLE_ON | address present |
| NFC | ON | `mState=on`, `com.android.nfc` present |
| Battery/charging | OK | 100%, USB powered, health 2, 24 °C |
| Thermal | NORMAL | Thermal Status 0; CPU 68.7 °C, ap_ntc 37.8 °C, battery 24 °C |
| SELinux | ENFORCING, CLEAN | `getenforce=Enforcing`, 0 real `avc: denied` |
| Vibrator | PRESENT | VibratorManagerService active |

Conclusion: **no sensor is missing.** The reported proximity problem is therefore in the
in-call screen-off path, not the sensor HAL. `dumpsys power` shows the proximity flags
present (`mProximityPositive=false`, `mRequestWaitForNegativeProximity=false`).

## 120 Hz / SurfaceFlinger — IMPORTANT, do not bake

Stock A15 ships `debug.sf.use_phase_offsets_as_durations=1`; ours ships `0`.

Setting it to **1 on our A17 build crash-loops the device**:

    F DEBUG: #08 pc ... surfaceflinger  (android::SurfaceFlinger::initScheduler...)
    F DEBUG: #09 pc ... surfaceflinger  (android::SurfaceFlinger::init()+1148)
    F DEBUG: #10 pc ... surfaceflinger  (main+316)

SurfaceFlinger dies during `initScheduler`, restarts endlessly, and system_server never
starts (`sys.boot_completed` empty, load avg ~13, `Can't find service: power`).

Therefore:
- **Do NOT bake `debug.sf.use_phase_offsets_as_durations=1`.** "Stock parity" was a wrong
  assumption; this setting is not portable across SurfaceFlinger versions.
- The previously recorded "18.0% -> 3.8% -> 14.1%" jank figures are **retracted as
  unreliable**, because that prop crashes SF outright on this build.

Measured instead (scrolling Settings, 20 swipes, prop=0): **1,557 frames rendered,
0 janky frames (0.00%)**. Normal app scrolling is smooth. The jank in the earlier session
was almost certainly blur-heavy shade rendering, which this workload does not exercise.

Recovery used: revert prop to 0 in `/vendor/build.prop` via `adb remount` overlay, reboot.
Fallback if that ever fails: `fastboot flash vendor restore-vendor.img` (prop=0).

## Note on data state

With Wi-Fi connected and validated, cellular data correctly reports
`mDataConnectionState=0 (DISCONNECTED)` — Wi-Fi is the default network. This is normal,
not a regression.

---

# Status-bar icon investigation (todo #32) — RESOLVED, no ROM bug

## LTE indicator: WORKS

Screenshot with Wi-Fi disabled (cellular active) shows **LTE** + signal bars in the status
bar. The earlier "LTE icon not showing" report was during the period when Wi-Fi was the
active default network and cellular data was legitimately disconnected.

An intermediate `dumpsys` reading of `MobileIconGroup: G` was a **false signal** from a
truncated grep — the rendered UI clearly shows LTE.

## VoLTE badge: not rendered by design

AOSP / Pixel-style SystemUI does not draw a status-bar "VoLTE" badge. That indicator is a
Samsung/OnePlus-style vendor addition. Nothing is broken; there is nothing to fix.

## The "!" on the signal icon: carrier HTTP filter, not the ROM

With data connected (`10.102.181.48`, ping 8.8.8.8 OK) Android marks the network
NOT_VALIDATED, because the connectivity check is intercepted:

    curl -D - http://connectivitycheck.gstatic.com/generate_204
    HTTP/1.1 302 Found
    Location: http://filter.ncnd.jazz.com.pk/          <-- Jazz's content filter

    https://www.google.com/generate_204   -> curl (7) Could not connect to port 443
    https://www.wikipedia.org             -> 000
    https://github.com                    -> 000
    https://dns.google                    -> 200  (some hosts allowed)
    forced IPv4 (-4)                      -> still 000 (not an IPv6 problem; no IPv6 addrs)
    DNS resolution                        -> OK (www.google.com resolves)

A validation endpoint must return 204; a 302 means "captive portal", so the icon shows "!".
This is **carrier/plan-level filtering on this SIM**, identical on stock. Not actionable in
the ROM. IMS is unaffected because it runs on its own PDN.

## Bonus finding: IMS PDN is correctly separate

    NetworkAgentInfo{network{101} ni{MOBILE[LTE] CONNECTED extra: connect.mobilinkworld.com}}
    NetworkAgentInfo{network{103} ni{MOBILE[LTE] CONNECTED extra: ims}}

A dedicated `ims` bearer exists — correct VoLTE architecture, confirming the fix is clean.

---

# Kernel panic: root cause and mitigation (todo #31)

## Confirmed from /sys/fs/pstore/console-ramoops-0 (the device's own crash log)

    [  144.169317] Unable to handle kernel NULL pointer dereference at virtual address 0x80
    [  144.169360] Internal error: Oops: 96000006 [#1] PREEMPT SMP
    [  144.185182] pc : isolate_migratepages_block+0x7e4/0x14f0
    [  144.185185] lr : isolate_migratepages_block+0x260/0x14f0
    [  144.185587] CPU: 6 PID: 73 Comm: kcompactd0  Tainted: P W O  5.10.218-android12-9...
    [  144.185670]  compact_zone+0xb84/0x1368
    [  144.185672]  kcompactd+0x5dc/0x9b8
    [  144.185675]  kthread+0x150/0x200

The faulting context is **kcompactd0** — the *proactive/background* compaction thread, not
an allocation-triggered (direct reclaim) compaction. Kernel is our GKI 5.10.218; stock
ships 5.10.240. Tainted P W O confirms out-of-tree modules loaded.

## Mitigation applied (removes the faulting path)

    /proc/sys/vm/compaction_proactiveness     20 -> 0     (proactive compaction off)
    /proc/sys/vm/compact_unevictable_allowed   1 -> 0

With proactiveness 0, kcompactd0 is not woken to do background compaction, so the crashing
code path is not entered. THP was already `never`. Direct-reclaim compaction still exists
but has not been the observed trigger.

Baked for persistence via `device/motorola/cancunn/init.cancunn.rc` (writes both sysctls
on `post-fs-data`) plus `PRODUCT_COPY_FILES` -> `/vendor/etc/init/init.cancunn.rc`.

Trade-off: without proactive compaction, high-order allocations may fail more often under
long uptime (minor performance risk, no stability risk). Acceptable versus a NULL-deref
kernel panic.

## Real fix (still open)

Match stock's kernel generation: GKI **5.10.240** plus the matching `vendor_dlkm`, which is
where MTK/Google fixed this class of compaction fault. That is a separate, larger task
(boot.img + vendor_dlkm must move together, or modules will not load).

---

# RESOLVED: screen blanks ~10 s after waking / on incoming calls (todo #29)

## Correction to the earlier hypothesis

My initial guess was "proximity sensor stuck at near / Motorola pocket mode". That was
wrong. The proximity hardware is healthy: `mn78xxx_p` reports 5.00 (far), and
`MotSpeakerHelperProximity: mCurProximityState = FAR (5.000000)`, `mProximityPositive=false`,
with `screen_off_timeout = 60000` set correctly by the user.

## Actual root cause

`frameworks/base/packages/SystemUI/res/values/config.xml:29`

    <integer name="config_lockScreenDisplayTimeout">10000</integer>

`NotificationShadeWindowControllerImpl` applies it to the keyguard/shade window whenever the
keyguard is showing (`timeout = mLockScreenDisplayTimeout;` then
`mLpChanged.userActivityTimeout = timeout;`). A window-level userActivityTimeout OVERRIDES
the user's screen-off timeout, so the screen slept after 10 s. Power log proof:

    Powering off display group due to timeout (millisSinceLastUserActivity=10003)
    Going to sleep due to timeout (screenOffTimeout=60000, activityTimeoutWM=10000)

Both symptoms follow: wake -> keyguard -> 10 s -> blank -> power button again; incoming call
shown on the keyguard -> same 10 s -> blank. Proximity was never involved.

## Fix (verified on device)

Resource overlay raising the value to 60000:

    userActivityTimeout 10000 -> 60000
    t=5s AWAKE | t=12s AWAKE | t=20s AWAKE | t=25s AWAKE     (previously Dozing by t=12s)

Source kept in this repo at `rom-overlays/lockscreen-timeout/`
(`runtime_resource_overlay` = `LockscreenTimeoutOverlay`, product_specific, platform signed).
Needs adding to PRODUCT_PACKAGES to ship in the ROM.

Install note: first attempt failed with
`INSTALL_FAILED_DEPRECATED_SDK_VERSION: ... found 0` until
`<uses-sdk android:minSdkVersion="24" android:targetSdkVersion="37"/>` was added.

---

# OTA artifact verification (todo #25)

    custom_cancunn-ota.zip
      size   2,517,716,316 B
      sha256 87d89243e094fdc6238b5d42...
      entries: META-INF/com/android/metadata(.pb), apex_info.pb, care_map.pb,
               payload.bin (2,517,708,332 B), payload_properties.txt,
               META-INF/com/android/otacert

## Signed — correction to a first-glance conclusion

My first check looked for `META-INF/CERT.RSA` / `MANIFEST.MF` and found none, which looked
like an unsigned OTA. That was wrong: the build signs with `signapk.jar -w`, i.e.
**whole-file signing**, where the signature lives in the ZIP comment block.

    zip comment        : "signed by SignApk"
    build log          : "Signing the output file ... with key
                          build/make/target/product/security/testkey"

## Key used: AOSP testkey, not our platform key

    otacert SHA-256    : A4:0D:A8:0A:59:D1:70:CA:A9:50:CF:15:C1:8C:45:4D:47:
                         A3:9B:26:98:9D:8B:64:0E:CD:74:5B:A7:1B:F5:DC   (= testkey)
    platform key       : C8:A2:E9:BC:CF:59:7C:2F:B6:DC:66:BE:E2:93:FC:13:
                         F2:FC:47:EC:77:BC:6B:2B:0D:52:C1:1F:51:19:2A:B8

This matches the build fingerprint's `test-keys`. Normal for unofficial builds (most
community ROMs ship testkey-signed), but it must be disclosed in the release notes: any
party holding the public AOSP testkey can produce firmware that the device will accept.

## Payload note

`payload.bin` is 2.5 GB and `payload_properties.txt` carries FILE_HASH/FILE_SIZE/
METADATA_HASH/METADATA_SIZE. Because the zip is whole-file signed, the payload is covered
by that signature rather than a separate payload signature.

## Still open for this gate

- Recovery path not exercised on-device (A/B device: recovery lives in vendor_boot). Would
  need an actual `adb reboot recovery` test.
- A signed OTA has not been applied end-to-end; installs so far used fastboot images.

---

# CORRECTION: our kernel IS the stock kernel (todo #35 premise was wrong)

Earlier notes claimed "our GKI 5.10.218 vs stock 5.10.240". Verified against the real
images and that is **false**.

Parsed both boot images (Android boot header v4, gzip-compressed kernel) and compared the
decompressed kernels:

    STOCK boot_b (pre-flash backup, build V1UDS35H.26-14-6-10)
      gz sha256 6646abc802b16fb0...  raw 46,850,828 B
      version 5.10.218-android12-9-00057-g5659b677bceb-ab12885890

    OURS restore-boot.img (our A17 ROM)
      gz sha256 6646abc802b16fb0...  raw 46,850,828 B
      version 5.10.218-android12-9-00057-g5659b677bceb-ab12885890

    kernels identical: True   (both kernel_size 19,616,233 B, gzip)

This is expected given the deliberate "kernel prebuilts from stock images, no kernel build"
decision: our ROM ships stock's kernel unchanged.

## Consequences

1. **The kcompactd panic is not a porting regression.** It exists in the stock kernel too.
   Our ROM cannot have introduced it. It is a vendor kernel defect that would equally
   affect stock A15 under the same conditions.
2. **The `compaction_proactiveness=0` mitigation remains the right call** — it removes the
   faulting path (kcompactd) at negligible cost, and is not fighting a self-inflicted bug.
3. **"Upgrade to stock-matching 5.10.240" is not possible from material we hold.** There is
   no 5.10.240 kernel in this device's firmware. Getting a newer kernel requires a newer
   Motorola firmware release (e.g. the Tracfone -2-11 build or a later OTA) to source the
   kernel AND its matching vendor_dlkm. Not currently available locally.
4. Note: no stock `vendor_dlkm` image exists in the 2026-11-24 backup set, so a
   kernel+modules swap would first require sourcing that pair from stock firmware.

## Verification method (reusable)

    header v4: kernel_size = u32 at offset 8, ramdisk_size = u32 at 12
    kernel starts at page 4096; gzip magic 1f8b; decompress then grep
    "Linux version 5.10."
