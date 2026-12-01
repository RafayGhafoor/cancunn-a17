# Modem SIM-lock bypass — applied and verified (2026-12-01)

Tool: [lentm88/cancunn-freedom](https://github.com/lentm88/cancunn-freedom) (AGPL/MIT-derived,
built on andrewwm/vegas-freedom and Articfox291/kansas-modem-unlock).

## What it is (and is NOT)

It is a **SIM-lock evaluation patcher** for `md1img`. It force-returns LEGAL/pass from the
SIM-lock checks:

    force-legal       custom_check_link_sml_legal_sim_rule -> LEGAL(1)
    sl-check-force    sml_sl_Check -> pass(1)
    gate-e6ba..e6f8   smu_check_sml gates -> nop/fall-through

It does **NOT** unlock NR bands, ENDC, or 5G of any kind. Verified: 5G remains unavailable
here because the serving cell offers no ENDC (LTE B3, EARFCN 1850, 20 MHz, ~-100 dBm).

## Our firmware vs the tool's profile — offsets relocate

| | Tool profile | Our device |
|---|---|---|
| Build | V1UDS35H.26-14-6-2-11 (Tracfone) | V1UDS35H.26-14-6-10 |
| Baseband | MT6855N_TC2_SP_V44_P47_05_126R | MT6855N_TC2.SP.V44.P24.05.103p |
| Trimmed md1img | 69,540,448 B | 69,458,112 B |

The profile's hardcoded offsets do not apply to us; `check` resolved all 8 sites by CATI
symbol scan + microMIPS32 bitmask (TIER 2/3), giving OUR offsets:

    0x2518be  force-legal
    0x261810  sl-check-force
    0xca0ee4  gate-e6ba
    0xca0f12  gate-e6e2
    0xca0f18  gate-e6e8
    0xca0f20  gate-e6f0
    0xca0f24  gate-e6f4
    0xca0f2a  gate-e6f8

## Verification of the built image (independent of the tool's own audit)

- 8/8 sites hold the `new` bytes; all other sampled offsets byte-identical to stock.
- The apparent "29 MB diff" is NOT corruption: re-signing grows `cert2` 1019 -> 1109 bytes
  (+ alignment = +96 B file size), which shifts the trailing certificate region.
  `md1rom @ 0x0, size 34,582,368; cert1 @ 0x20fb160 (1781); cert2 @ 0x20fba60` on both.
- `verify_mtk_image.py` reports `CERT1 img_type 0x02000001 vs expected 0x02000000` on the
  STOCK image as well — pre-existing, unrelated to patching.

## Flashing

Two aborts first, both from my own pre-flight logic, both safe:
1. `securestate=FAILED` — was in fastbootd (`is-userspace: yes`), where `securestate` is an
   "Unknown variable". Modem is a physical partition: flash from **bootloader** mode.
2. `securestate=engineering` — a permissive engineering bootloader, not locked. Accept
   `flashing_unlocked` OR `engineering`.

Flashed from bootloader to the **active slot only**: `fastboot flash md1img_b <image>`.

## Post-flash verification (all green)

    baseband : MT6855N_TC2.SP.V44.P24.05.103p   (unchanged)
    sim.state: LOADED          lockcount: 5
    operator : Jazz            network  : LTE
    IMS      : mImsMmTelRegistrationState = 2  (VoLTE still registered)
    data     : mDataConnectionState = 2
    live partition re-dump: 8/8 patches present

## IMPORTANT caveat

The patch was applied to **slot b only** (the active slot). If the boot slot ever switches
(e.g. an OTA installing to `_a`), the other slot still has the stock modem. Re-run
`unlock_modem.py flash` after any slot switch.

Stock modem backups (verified, full partition):
    ~/moto-backups/modem-preims/md1img_a.img  60a670db...
    ~/moto-backups/modem-preims/md1img_b.img  cf8a8b02...   (revert target for slot b)
