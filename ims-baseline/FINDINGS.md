# Stock A15 vs our A17 ROM — IMS comparison (same SIM, same cell, Jazz 410-01)

## STOCK (cancunn:15/V1UDS35M.26-14-6-10) — WORKS
- mVopsSupport = 1 (SUPPORTED), mEmcBearerSupport = 1
- mMdEreg stat = 1 (full home registration)
- mImsRegistered = true; MMTEL registers
- modem URCs: +EIMSREGURI=*** active
- AT> AT+EIMSCFG=1,0,0,0,1,1        <-- volte=1, vilte=0, wfc=0, viwifi=0, ims=1, mask=1
- AT traffic visible (AT> / AT<), AT+EIMSGEO, AT+EWIFISIGLVL("wlan")
- MotoOemRIL also gets OEM_HOOK_RAW error 2 for AT+MOTAPCFG -> that error is NORMAL, not our bug
- carrier_volte_available_bool = true

## OUR ROM (A17, custom_cancunn) — FAILS
- mVopsSupport = 3 (NOT SUPPORTED)
- mMdEreg stat = 6 (SMS-only attach)
- MMTEL = not registered, mImsRegistered = false
- no +EIMSREG URCs
- +EIMSCFG:3,3,1,1,1,1              <-- DIFFERENT: vilte/wfc/viwifi enabled (3,1,1) vs stock 0,0,0
- AT channel dead until vendor lib vendor.mediatek.hardware.atci@1.0.so was added (real ROM defect)

## LEADING HYPOTHESIS
Our AP pushes vilte/wfc/viwifi enabled in EIMSCFG; stock pushes them 0. Test: set
persist.vendor.mtk.volte.enable=1, persist.vendor.mtk.vilte.enable=0,
persist.vendor.mtk.wfc.enable=0, persist.vendor.mtk.viwifi.enable=0
so the modem receives exactly stock's 1,0,0,0,1,1, then check for +EIMSREG / MMTEL registration.
