# VoWiFi (WFC) state probe — read-only, changes nothing

Read-only first: enabling WFC visibility can alter the modem's EIMSCFG payload and we do
not want to regress VoLTE (which now works) without knowing the starting state.

## Framework side

    adb shell dumpsys activity service com.android.phone | grep -iE "wfc|wifi.?calling"
    adb shell dumpsys telephony.registry | grep -iE "wfc|iwlan"
    adb shell settings get global wfc_ims_enabled
    adb shell sqlite3 /data/user_de/0/com.android.providers.telephony/databases/telephony.db \
        "SELECT _id,carrier_name,wfc_ims_enabled,wfc_ims_mode FROM siminfo;"

## Carrier config

    adb shell dumpsys carrier_config | grep -E "carrier_wfc_ims_available_bool|editable_wfc_mode_bool|carrier_default_wfc_ims_mode_int|carrier_wfc_ims_roaming"

Expected after the CarrierConfig fix: `carrier_wfc_ims_available_bool=true`.
Known gap from earlier: `carrier_default_wfc_ims_mode_int=1` but `editable_wfc_mode_bool=true`,
so the framework never applies the default and the subscription stored mode was UNKNOWN(-1).

## IMS / modem

    adb shell logcat -d -b radio | grep -aE "IWLAN|isOnWfc|WFC_|wfc" | tail -20
    adb shell logcat -d | grep -aiE "epdg|ikev2|ike session|wlan.*registration|WlanIms"
    adb shell getprop | grep -iE "wfc|iwlan|epdg"

ePDG for Jazz: `epdg.epc.mnc001.mcc410.pub.3gppnetwork.org` -> 119.160.84.248 (~81 ms).
A real WFC registration requires an IKE/IPsec tunnel to that address, so check for an
established IKE SA rather than trusting the UI toggle.

## Guard rails learned tonight

- `persist.vendor.mtk_dynamic_ims_switch` must stay `0`; with `1` the vendor rild re-takes
  IMS management and resets `mtk.wfc.enable`.
- Advertising wfc/viwifi/vilte in `EIMSCFG` broke IMS entirely before (`3,3,1,1,1,1`).
  Stock registers VoLTE with `EIMSCFG=1,0,0,0,1,1` (wfc bit 0) while still supporting
  VoWiFi in the framework — so the modem WFC bit is NOT required for VoWiFi.
- Any change here must be reverted if `mImsMmTelRegistrationState` drops below 2.

---

# RESULT (2026-12-01 11:10): VoWiFi NOT POSSIBLE on this ROM as built

## What was proven

| Step | Result |
|---|---|
| Carrier config allows WFC | `carrier_wfc_ims_available_bool=true`, mode 2 (wifi-preferred) |
| siminfo set | `wfc_ims_enabled=1, wfc_ims_mode=2` |
| Framework toggle | `isWfcEnabledByUser=true`, `isWfcEnabledByPlatform=true` |
| Modem flag | `persist.vendor.mtk.wfc.enable=1`, EIMSCFG `1,0,1,0,1,1`, VoLTE still `reg=2` |
| IWLAN registration | **NONE** |
| IKE/IPsec SA to ePDG 119.160.84.248 | **NONE** |
| Persistent error | `SMSVC: getSubscriptionProperty: Invalid subId -1, columnName=wfc_ims_enabled/wfc_ims_mode/wfc_ims_roaming_enabled` |

## Why (structural, not configuration)

    IWLAN app:      NOT INSTALLED (no com.google.android.iwlan, no com.android.iwlan)
    ImsService.apk: 0 WFC/IWLAN classes
    /vendor:        no wfc/ims binaries, no libwfc*, no wfc init rc

`ro.telephony.iwlan_operation_mode=AP-assisted` means the IPsec tunnel to the ePDG must be
built by the framework's IWLAN service — which this ROM does not ship. And the grafted
ImsService contains no WFC implementation, so even with a tunnel there is nothing to
register over it.

Conclusion: VoWiFi requires adding the IWLAN service APK **and** a WFC-capable IMS stack
(same class of work as grafting stock's IMS jars). Not a prop fix. Deprioritised in favour
of VoLTE, which works.

Reverted `persist.vendor.mtk.wfc.enable=0` to restore stock-identical `EIMSCFG`
(`1,0,0,0,1,1`) since the wfc bit enabled nothing.

---

# UPDATE (2026-12-01 15:58): IWLAN app now built and installed — blocked on Wi-Fi association

## Correction to the earlier "not possible" conclusion

An earlier section concluded VoWiFi was structurally impossible ("0 WFC/IWLAN classes").
**That check was wrong** — it listed APK *filenames*, which cannot see classes inside
classes.dex. Inspecting the dex shows the MTK IMS stack DOES implement WFC:

    unzip -p ImsService.apk classes.dex | strings | grep -icE "wfc|wificalling|iwlan"  -> 295
    samples: mIsWfcSettingsOn, mWfcPdnState, wfcPreference, wfcRegErrorCode,
             mCurWfcMode, wfcCfg, wfcEnabled

The actual gap was that **no IWLAN app was installed**, while
`ro.telephony.iwlan_operation_mode=AP-assisted` means that app builds the IPsec tunnel.
AOSP ships it in our own tree (packages/services/Iwlan, module `Iwlan`, package
`com.google.android.iwlan`) but it was never in PRODUCT_PACKAGES, so it was never built.

## What was done

1. `PRODUCT_PACKAGES += Iwlan` added to device/motorola/cancunn/device.mk (receipted).
2. Full build sealed; APK produced at
   `system_ext/priv-app/Iwlan/Iwlan.apk` (237,791 B, platform-signed c8a2e9bc).
3. Installed via the remount overlay into /system_ext (no full flash needed):
   - /system_ext/priv-app/Iwlan/Iwlan.apk
   - /system_ext/etc/permissions/privapp-permlist_com.google.android.iwlan.xml
   - /system_ext/etc/sysconfig/sysconfig_com.google.android.iwlan.xml

Verified after reboot:

    pm path                       /system_ext/priv-app/Iwlan/Iwlan.apk
    PRIVILEGED flag               yes
    READ_PRIVILEGED_PHONE_STATE   granted=true
    siminfo                       1|Jazz|wfc_ims_enabled=1|wfc_ims_mode=2
    isWfcEnabledByUser            true
    mImsMmTelRegistrationState    2   (VoLTE unaffected)

## Current blocker: Wi-Fi will not associate

    cmd wifi status              "Wifi is not connected"
    wlan0                        no IP
    dumpsys wifi                 SSID: <unknown ssid>
    scan stale 511 s, later fresh scans OK (nets visible incl. 5 GHz BSSID at -71 dBm)
    supplicant errors            SupplicantStaIfaceHalAidlBase ... ClientModeImpl L2ConnectedState

So VoWiFi has never been exercised — there is no WLAN to tunnel over. Everything on the
phone side is ready. Next step requires the user to connect Wi-Fi (R1 appears to be a
hidden SSID; password may have changed, or router-side filtering).

Once Wi-Fi associates: check isOnWfc, whether the iwlan service starts, and for a real
IKE/IPsec SA to the Jazz ePDG 119.160.84.248. If still no tunnel then, the next knob is
`persist.vendor.mtk.wfc.enable=1` (currently 0) — re-verify VoLTE=2 after changing it.
