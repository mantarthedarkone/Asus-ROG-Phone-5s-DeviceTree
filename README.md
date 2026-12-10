# anakin — ASUS ROG Phone 5s (ZS676KS / ASUS_I005D)

Unofficial LineageOS 23.2 (Android 16) device tree.

## Status

Tested on a ZS676KS (a Canadian carrier) with stock modem firmware **WW-33.0210.0210.200**
(baseband `…79`). Last updated 2026-12-09.

### Working

| Area | Notes |
|------|-------|
| Boot / display / touch | 60/90/120/144 Hz modes exposed |
| Mobile data | LTE + 5G NSA confirmed (dual-SIM DSDS config) |
| Wi-Fi | Works after a clean wipe (ships the `wpa_supplicant.conf` template) |
| Bluetooth | Works |
| Wi-Fi hotspot | Stock HIDL `hostapd@1.2`; 2.4 GHz SoftAP, runs alongside a Wi-Fi client connection |
| Audio (speakers) | Dual CS35L45 amps over SEN_MI2S; configs in `/vendor/etc/audio/sku_lahaina/` |
| Cameras | Preview and capture; stock CamX + CVP face-detection models |
| NFC | NXP PN553; reads tags; FIDO2 with a YubiKey confirmed |
| USB-C OTG | USB security keys / accessories detected |
| Google apps | MindTheGapps (Android 16) in the build; passkey sign-in works |
| Root | KernelSU v0.9.5, from a separately built boot image (not built from this tree yet) |
| Kali NetHunter | NetHunter app + Kali chroot work with KernelSU root |
| Charging | Normal charging works; see HyperCharge below |

### Not working

| Area | Notes |
|------|-------|
| Fingerprint (Goodix optical UDFPS) | Off (`ANAKIN_FINGERPRINT=false`). The TA loads, but sensor wakeup returns `GF_ERROR_SENSOR_NOT_AVAILABLE`. It also fails on GSIs with the stock kernel, so a stock **system**-side step is missing. Help wanted. |
| Vibration | Haptics hardware probes fine (pm8350b hv-haptics + aw8697), but no vibrator HAL is shipped ("No vibrator found"). Fix: QTI AIDL `vendor.qti.hardware.vibrator.service`; next build. |
| AirTriggers (shoulder buttons) | Disabled (`init.airtrigger.disable.rc`); not investigated yet |

### Untested

Voice calls / VoLTE / SMS, GPS fix, wired headphones and microphones,
HyperCharge (65 W over the side port), rear RGB logo / back OLED, video
hardware decode, offline (power-off) charging.

### Security caveats

- **SELinux is permissive** (bring-up).
- **/data is not encrypted** (`ro.crypto.state=unsupported`).
- KeyMint / Gatekeeper are the **software** implementations (hardware keymaster not wired up yet).

Treat this as a development / pentest device, not a daily driver for sensitive data.

## Build

```bash
# MindTheGapps is on by default and must be in vendor/gapps:
#   git clone --depth 1 -b baklava https://gitlab.com/MindTheGapps/vendor_gapps.git vendor/gapps
# ANAKIN_BUILD_GAPPS=false m bacon   # build without GApps

# ANAKIN_BUILD_KSU is a placeholder: vendor/kernelsu doesn't exist yet, so it
# currently does nothing. Root comes from a KernelSU boot image for now.

lunch lineage_anakin-bp4a-userdebug
m bacon
```

Kernel: `kernel/asus/sm8350`, defconfig `anakin_qgki_defconfig`.

## Blobs

Proprietary files are **not** in this repo. Extract them from stock **WW-33.0210.0210.200** (Android 13).
The stock DTB/DTBO and your own `wlan_mac.bin` also go in locally; see `prebuilt/README.md`.

```bash
./extract-files.py adb
```

## Deviations worth knowing

- **Prebuilt stock DTB/DTBO** — kernel multi-DTB packs non-lahaina boards; ABL rejects boot. Temporary until device DTBs are built cleanly.
- **Boot header v3 only** — stock ABL rejects v4.
- **Software KeyMint + soft gatekeeper**: the hardware keymaster path isn't wired up yet.
- **Radio needs a healthy modem EFS.** If the modem is stuck in FTM with a blank IMEI on every ROM (stock too), that's damaged EFS, not this tree. See `FTM-MODEM.md` / `RADIO-IDENTITY.md`.
- **SELinux permissive** on cmdline for bring-up.

Root (KernelSU) and NetHunter are **not** built into the product yet: KernelSU comes from a separately built boot image, and NetHunter is installed from the NetHunter Store.

## Maintainers

Unofficial / community — not an official LineageOS device.
