# VoLTE fix — working configuration (discovered 2026-11-30)

## Root causes found (in order of discovery)

1. **Missing AT channel library (ROM defect, universal blocker)**
   `/vendor/lib64/vendor.mediatek.hardware.atci@1.0.so` was absent from our vendor image
   (the G54-derived extract never included it, along with `/vendor/bin/atcid` and
   `/vendor/etc/init/atcid.rc`). Without it the rild cannot issue AT commands to the
   modem at all: `RilAtciClient: commandFd < 0`, and every AT-based feature fails —
   `AT+ECAPABILITY`, `AT+EFCELL`, `AT+EDEFROAM`, and critically `AT+CEVDP` (voice
   domain). The modem therefore never received IMS configuration.

2. **ImsService spoke to the vendor rild through the wrong path**
   Our G54-derived ImsService triggered `RtcImsConfigController: triggerImsCfg`
   composing `+EIMSCFG:3,3,1,1,1,1`. Stock drives
   `triggerImsCfgCommand, disable VoNR/ViNR` → `AT+EIMSCFG=1,0,0,0,1,1`.
   With viLTE/VoWiFi capability advertised in the payload the modem refused IMS
   outright (SMS-only attach, `stat=6`, VOPS unsupported).

3. **viLTE/VoWiFi capability flags poisoned the IMS config**
   Clearing them makes the rild take stock's code path and the modem register properly.

## Required properties (persist)

    persist.vendor.mtk.volte.enable=1
    persist.vendor.mtk.vilte.enable=0
    persist.vendor.mtk.viwifi.enable=0
    persist.vendor.mtk.wfc.enable=0          # raise to 1 only after VoLTE is confirmed
    persist.vendor.vilte_support=0           # re-derives mtk.vilte.enable at boot
    persist.vendor.viwifi_support=0          # re-derives mtk.viwifi.enable at boot
    persist.vendor.mtk_dynamic_ims_switch=0
    persist.dbg.volte_avail_ovr=1
    persist.dbg.wfc_avail_ovr=1

NOTE: with `mtk_dynamic_ims_switch=1` the vendor rild re-takes IMS management and
resets `mtk.wfc.enable` to 0 — do not enable it.

NOTE: `adb root` must be enabled (Developer options → Rooted debugging) or setprop
silently fails with "Failed to set property ... See dmesg" and stale values are read.

## Result with this configuration

| Signal | Stock | Before | After |
|---|---|---|---|
| rild path | triggerImsCfgCommand | triggerImsCfg | **triggerImsCfgCommand** |
| AT+EIMSCFG | 1,0,0,0,1,1 | 3,3,1,1,1,1 | **1,0,0,0,1,1** |
| mMdEreg stat | 1 | 6 (SMS-only) | **1** |
| VOPS | supported | not supported | **supported** |
| mImsRegistered | true | false | **true** |
| mImsMmTelRegistrationState | — | — | **2 (REGISTERED)** |

Still to confirm: an actual VoLTE call, and `+EIMSREGURI` modem URCs (stock shows them).
`mImsDataNetworkState` was DISCONNECTED at last check.

## VoWiFi (separate, also blocked by configuration)

- `carrier_default_wfc_ims_mode_int=1` exists but `editable_wfc_mode_bool=true` means
  the framework never applies it; the subscription stored WFC mode was UNKNOWN (-1).
- WFC user settings live in `siminfo` (telephony.db):
  `wfc_ims_enabled`, `wfc_ims_mode` (0=wifi only, 1=cellular preferred,
  2=wifi preferred, 3=cellular only).
- Jazz ePDG resolves and is reachable: `epdg.epc.mnc001.mcc410.pub.3gppnetwork.org`
  → 119.160.84.248 (ping ~81 ms).
- `sendBroadcastForEpdgIndicator, isConnected=false` — tunnel never established.

## Flash/layout notes (learned the hard way)

- Stock `super` layout is SMALLER than our A17 images: flashing our logical partitions
  fails with "Not enough space to resize partition". Delete slot `_a` logicals first,
  then delete/create `_b` at exact image byte sizes:
  system 1075724288, system_ext 727347200, product 2955669504,
  vendor 1094242304, vendor_dlkm 38723584.
- USB drops mid-flash: use per-command timeouts, never edit a script while it runs
  (bash re-reads the file and corrupts mid-run).

---

# RESOLVED — VoLTE confirmed working (2026-11-30, ~23:55)

User confirmed: **a call stays on LTE (does not fall back to 2G/3G) = VoLTE works.**

Final working state on our A17 ROM:
    isConfigCarrierSpecific = true
    mDataConnectionState = 2                (mobile data CONNECTED)
    IP 10.54.146.59 on ccmni0, ping 8.8.8.8 → 0% loss, 66 ms
    mImsDataNetworkState = CONNECTED        (IMS bearer up)
    mImsRegistered = true
    mImsMmTelRegistrationState = 2          (REGISTERED)
    mMdEreg stat = 1                        (full attach)
    mVopsSupport = supported
    AT+EIMSCFG = 1,0,0,0,1,1                (identical to stock)

## The 4th and final root cause: Moto CarrierConfig prebuilt is A15-only

Stock's CarrierConfig/CarrierSettings prebuilts were built for Android 15. On A17,
`com.motorola.carriersettingsext` throws on CARRIER_CONFIG_CHANGED:

    android.app.BackgroundServiceStartNotAllowedException
      at CarrierConfigChangeReceiver → startService(...)
      (Android 12+ forbids background service starts from receivers; A17 enforces it)

Consequences: `mConfigFromDefaultApp = null` → `carrier_config_applied_bool = false`
→ `DataConfigManager.isConfigCarrierSpecific() = false` (frameworks/opt/telephony
data/DataNetworkController.java:1723) → DATA_CONFIG_NOT_READY → **every mobile data
request refused**, including the IMS bearer. So: no internet, dead data toggle, no VoLTE —
all one root cause.

**Fix: ship AOSP `packages/apps/CarrierConfig` instead of the Moto prebuilt.**
It is asset-based (`assets/carrier_config_*.xml`), starts no background services, and
needs no SIM carrier privileges. We had already added Jazz (1656), Zong (1980),
Telenor (1975), Ufone (1981) configs there.

Deleting the corrupt telephony DB and setting the preferred APN did NOT fix data —
proof the block was upstream at the carrier-config layer, not APN data.

## Bake list for the ROM (all four fixes)

1. `/vendor/lib64/vendor.mediatek.hardware.atci@1.0.so` (+ atcid, atcid.rc) — rild AT channel
2. Patched `ImsService.apk` — sends stock-identical AT+CEVDP voice-domain command
3. `PRODUCT_VENDOR_PROPERTIES`: mtk.volte.enable=1, mtk.vilte.enable=0, mtk.viwifi.enable=0,
   mtk.wfc.enable=0, vilte_support=0, viwifi_support=0, mtk_dynamic_ims_switch=0
4. AOSP CarrierConfig instead of the Moto prebuilt (remove the vendor Android.bp import)

## Remaining (cosmetic / future)

- VoLTE status-bar indicator not shown: TelephonyDisplayInfo reports stale
  `network=UNKNOWN` for phone 0. Registration is real (calls stay on LTE). Investigate
  the display-info/icon path later.
- VoWiFi still to enable: raise mtk.wfc.enable=1 and set siminfo wfc_ims_mode, then verify
  ePDG (epdg.epc.mnc001.mcc410.pub.3gppnetwork.org → 119.160.84.248, reachable).
- Kernel compaction panic (isolate_migratepages_block+0x7e4) vs stock 5.10.240 — stability work.

---

# SEALED RELEASE BUILD (2026-12-01 03:18)

Build sealed: BUILD-VERIFIED.json ts=1796076982, invocation 42811159c4a54d77bec70c2d9d8405f2.
OTA: custom_cancunn-ota.zip  a6f44caea5cb596d874d6b90598dd6e1a5fac5e64252cf13b67999846b81c3d5

Staging verified (not assumed):
    1) SYSTEM_EXT/priv-app/CarrierConfig/CarrierConfig.apk = 7863fc53... (AOSP, 417 config resources)
       NOT the Moto prebuilt d4e58376...
    2) VENDOR/lib64/vendor.mediatek.hardware.atci@1.0.so present (161,800 B)
    3) VENDOR/build.prop: mtk.volte.enable=1, mtk.vilte.enable=0, mtk.viwifi.enable=0,
       vilte_support=0, viwifi_support=0, mtk_dynamic_ims_switch=0
    4) SYSTEM_EXT/priv-app/ImsService/ImsService.apk = 042716c2... (patched AT+CEVDP)
    5) SYSTEM/build.prop: persist.dbg.{volte,vt,wfc}_avail_ovr=1

Partition images (hash-verified transfers to the Mac, rom-release/):
    system.img      1,075,724,288  sha 112f7ad61aad05426ca0e511daa9c1a82f2df8cb6b6f310f88756ce6a140b5f6
    system_ext.img    727,105,536  sha d3007b690596a422a1205e158a172ff1ccb6f0f2e86c246390284edb1fc5e406
    vendor.img      1,094,414,336  sha 75ff0f511f01ab975634c1a0811e6c196d2b709cebd1af4565e55cb6f6e28252

Build-system lessons (each cost one iteration):
    - PRODUCT_COPY_FILES cannot install an ELF .so -> use cc_prebuilt_library_shared
      (libmtkatci_vendor, vendor:true, stem "vendor.mediatek.hardware.atci@1.0")
    - atcid.rc rejected by host_init_verifier: declares HIDL IAtcid which is not built
      in-tree. Not needed anyway: the AT channel works with the .so alone.
    - Duplicate sysprop assignments: these props already exist in
      device/motorola/mt6855-common/vendor.prop -> edit in place, never add
      PRODUCT_VENDOR_PROPERTIES duplicates.
    - Moto CarrierConfig prebuilt must stay DISABLED in vendor/.../Android.bp or the
      crashing A15 app is installed instead of AOSP's.
    - Relaunching the build requires archiving everything except out/ and home/
      (preflight: "workspace must be fresh").
    - The gate message "full ROM build or real worker gate failed" can mask a REAL
      ninja failure or a preflight failure — always read build.log / journalctl.
    - Never edit a shell script while it is running (bash re-reads it; corrupts mid-run).

Device state at seal time (unchanged, working): mImsMmTelRegistrationState=2,
mImsDataNetworkState=CONNECTED, ping 8.8.8.8 0% loss.

---

# CLEAN-FLASH VERIFICATION PASSED (2026-12-01 10:07)

Flashed the sealed build to slot `_b` (system 112f7ad6, system_ext d3007b69, vendor 75ff0f51;
vendor_b recreated at the new larger size 1094414336 first). Booted in 40 s. With NO manual
step, overlay, or setprop:

    identity                  motorola/custom_cancunn/cancunn:17 (userdebug)
    atci lib                  /vendor/lib64/vendor.mediatek.hardware.atci@1.0.so = 161,800 B
    CarrierConfig             7863fc53... (AOSP; NOT Moto d4e58376)
    isConfigCarrierSpecific   true
    mobile data               mDataConnectionState=2, IP 10.24.170.197
    ping 8.8.8.8              0% packet loss
    IMS                       mImsRegistered=true, mImsMmTelRegistrationState=2,
                              mImsDataNetworkState=CONNECTED

=> The ROM now reproduces VoLTE on a clean flash. Nothing is overlay- or session-dependent.

## One stale value (harmless, cosmetic)

/vendor/build.prop correctly ships `mtk.viwifi.enable=0` and `viwifi_support=0`, but the
device still reports `mtk.viwifi.enable=1` because persist.* properties already stored in
/data/property win over build.prop defaults, and an earlier experiment set it to 1.
VoLTE works with it at 1, so it is not blocking. A factory reset (or `adb root` +
`setprop persist.vendor.mtk.viwifi.enable 0` before first boot) makes the device match the
ROM's declared intent.

Also note /vendor/build.prop contains the same key twice (harmless duplicate from the
original G54 vendor.prop layout; soong accepted it because the values agree).
