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
