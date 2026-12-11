# anakin — ASUS ROG Phone 5s (ZS676KS / ASUS_I005D)

Unofficial LineageOS 23.2 (Android 16) device tree.

## Status

Tested on a ZS676KS (a Canadian carrier) with stock modem firmware **WW-33.0210.0210.200**
(baseband `…79`). Last updated 2026-12-11.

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
| Kali NetHunter | NetHunter app + Kali chroot work with KernelSU root. **Patch the app's chroot scripts** (see below) or binder can break |
| Charging | Normal charging and fast charging work |
| GPS | Location fix confirmed |
| Sensors | Stock Qualcomm SEE sensor stack (`sensors-blobs.mk`): 32 sensors incl. light, proximity, accel/gyro, grip (AirTrigger hardware) |
| Auto-brightness | Adaptive brightness via the ASUS light sensor (generic curve, to be tuned) |
| Vibration | QTI AIDL `vendor.qti.hardware.vibrator.service` on the pm8350b hv-haptics FF device; amplitude control + click/tick effects |
| SMS | Send/receive confirmed |
| Rear RGB logo | **Rear Light** app (`AnakinAura`): on/off, colour wheel, brightness, presets; restored at boot. Also scriptable via `persist.vendor.anakin.aura.r/g/b` then `.mode` (1 = static, 0 = off). Turns off with the screen |

### Not working

| Area | Notes |
|------|-------|
| Fingerprint (Goodix optical UDFPS) | Off (`ANAKIN_FINGERPRINT=false`). On the test unit the sensor also fails on **pure stock** firmware (TA wakeup returns `GF_ERROR_SENSOR_NOT_AVAILABLE`, chip ID all zeros), so it's a hardware fault on that unit, not this tree: power (3.15 V) and reset are correct, but the sensor never answers on SPI. Other ROG 5/5s owners report the same ([XDA thread](https://xdaforums.com/t/asus-rog-3-rog-5-rog-5s-fix-fingerprint.4355499/)). Untested on a unit with a working sensor; try `ANAKIN_FINGERPRINT=true` if yours works on stock. |
| Off-mode charging | Powering off on USB reboots into Android instead of charging while off (charging while on works) |
| AirTriggers (shoulder buttons) | Disabled (`init.airtrigger.disable.rc`); not investigated yet |

### Untested

Voice calls / VoLTE (test SIM has no voice plan), wired headphones and
microphones, AirTrigger gestures, back OLED, video hardware decode.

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
These device-specific files are git-ignored; provide them yourself before building:

| File | Source |
|------|--------|
| `prebuilt/dtbo.img`, `prebuilt/dtbo.img.stock` | stock `dtbo.img` from the ASUS WW-33.0210.0210.200 firmware (payload.bin) |
| `prebuilt/dtb/dtb0.dtb` .. `dtb3.dtb` | DTBs split out of the stock `vendor_boot` image |
| `wifi/wlan_mac.bin` | your phone's own `/vendor/firmware/wlan/qca_cld/wlan_mac.bin` (contains your Wi-Fi MAC; do not share) |

```bash
./extract-files.py adb
```

## Deviations worth knowing

- **Prebuilt stock DTB/DTBO** — kernel multi-DTB packs non-lahaina boards; ABL rejects boot. Temporary until device DTBs are built cleanly.
- **Boot header v3 only** — stock ABL rejects v4.
- **Software KeyMint + soft gatekeeper**: the hardware keymaster path isn't wired up yet.
- **Radio needs a healthy modem EFS.** If the modem is stuck in FTM with a blank IMEI on every ROM (stock too), that's damaged EFS, not this tree. Check `AT+CGSN` and diag NV 453 (FTM mode) before blaming the ROM.
- **SELinux permissive** on cmdline for bring-up.

### NetHunter chroot and binder

The NetHunter app's `bootkali_init` and `chrootmgr` bind-mount `/dev` into the
chroot as a *shared* mount, so its `dev/shm` / `dev/binderfs` mounts propagate
back onto the real `/dev` and can hide `/dev/binderfs` (new processes then
can't reach binder; shutdown hangs). Fix: right after each
`mount -o bind /dev "$MNT/dev"` line in
`/data/data/com.offsec.nethunter/scripts/{bootkali_init,chrootmgr}`, add

```sh
$BUSYBOX mount --make-rslave "$MNT/dev"
```

Re-apply after NetHunter app updates (the app re-extracts its scripts).

Root (KernelSU) and NetHunter are **not** built into the product yet: KernelSU comes from a separately built boot image, and NetHunter is installed from the NetHunter Store.

## Maintainers

Unofficial / community — not an official LineageOS device.
