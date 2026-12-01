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
