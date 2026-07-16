# anakin — ASUS ROG Phone 5s (ZS676KS / ASUS_I005D)

Unofficial LineageOS 23.2 (Android 16) device tree.

## Status

| Area | State |
|------|--------|
| Boot / display / touch | Working |
| Wi-Fi / Bluetooth | Working |
| Audio | Working (stock A13 audio impls replaced with AOSP HIDL + QTI primary) |
| RIL | SIM seen; modem data/voice still WIP |
| Fingerprint (Goodix UDFPS) | HAL present; crash in `setActiveGroup` (WIP) |
| Air Triggers | Disabled (`snt8100fsr` not ready) |
| NFC | Stubbed (NXP vendor not wired for 23.2) |

## Build

```bash
# Optional: MindTheGapps (default on if vendor/mindthegapps exists)
# ANAKIN_BUILD_GAPPS=false m bacon

# Optional: KernelSU manager + busybox + debug adb props
# ANAKIN_BUILD_KSU=true m bacon

lunch lineage_anakin-bp4a-userdebug
m bacon
```

Kernel: `kernel/asus/sm8350`, defconfig `anakin_qgki_defconfig`.

## Blobs

Extract from stock **WW-33.0210.0210.200** (Android 13):

```bash
./extract-files.py adb
```

## Deviations worth knowing

- **Prebuilt stock DTB/DTBO** — kernel multi-DTB packs non-lahaina boards; ABL rejects boot. Temporary until device DTBs are built cleanly.
- **Boot header v3 only** — stock ABL rejects v4.
- **Software KeyMint + soft gatekeeper** — hardware keymaster path blocked (qseecomd/RPMB). Required to pass boot for now.
- **SELinux permissive** on cmdline for bring-up.

Root (KernelSU) and NetHunter extras are **not** part of the default product; enable with `ANAKIN_BUILD_KSU=true`.

## Maintainers

Unofficial / community — not an official LineageOS device.
