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
| Wi-Fi | Works; each phone uses its own factory MAC (`/mnt/vendor/persist/wlan_mac.bin`, as on stock) |
| Bluetooth | Works |
| Wi-Fi hotspot | Stock HIDL `hostapd@1.2`; 2.4 GHz SoftAP, runs alongside a Wi-Fi client connection |
| Audio (speakers) | Dual CS35L45 amps over SEN_MI2S; configs in `/vendor/etc/audio/sku_lahaina/` |
| Cameras | Preview and capture; stock CamX + CVP face-detection models |
| NFC | NXP PN553; reads tags; FIDO2 with a YubiKey confirmed |
| USB-C OTG | USB security keys / accessories detected |
| Google apps | `gapps` package includes MindTheGapps (Android 16); passkey sign-in works. `vanilla` package has none |
| Root | KernelSU v0.9.5 built into the shipped kernel (`5.4.241-IAmTheDarkOne`); install the KernelSU manager app to use it |
| Kali NetHunter | NetHunter app + Kali chroot work with KernelSU root. **Patch the app's chroot scripts** (see below) or binder can break |
| Charging | Normal charging and fast charging work |
| GPS | Location fix confirmed |
| Sensors | Stock Qualcomm SEE sensor stack (`sensors-blobs.mk`): 32 sensors incl. light, proximity, accel/gyro, grip (AirTrigger hardware) |
| Auto-brightness | Adaptive brightness via the ASUS light sensor (generic curve, to be tuned) |
| SMS | Send/receive confirmed |
| Rear RGB logo | **Anakin Control** app, see [Anakin Control](#anakin-control) |
| AeroActive Cooler | Fan (off / 4 ASUS levels / max, live RPM) and cooler light, from **Anakin Control**. Cooler buttons not mapped yet |
| Performance profiles | Battery saver / Stock / MaxPower in **Anakin Control** |

### Not working

| Area | Notes |
|------|-------|
| Fingerprint (Goodix optical UDFPS) | Off (`ANAKIN_FINGERPRINT=false`). On the test unit the sensor also fails on **pure stock** firmware (TA wakeup returns `GF_ERROR_SENSOR_NOT_AVAILABLE`, chip ID all zeros), so it's a hardware fault on that unit, not this tree: power (3.15 V) and reset are correct, but the sensor never answers on SPI. Other ROG 5/5s owners report the same ([XDA thread](https://xdaforums.com/t/asus-rog-3-rog-5-rog-5s-fix-fingerprint.4355499/)). Untested on a unit with a working sensor; try `ANAKIN_FINGERPRINT=true` if yours works on stock. |
| Vibration | Software side works (QTI AIDL vibrator HAL drives the PM8350B hv-haptics, effects play), but the test unit's motor reads **Open circuit** in LRA impedance detection (hardware). Untested on a unit with a connected motor |
| Off-mode charging | Powering off on USB reboots into Android instead of charging while off (charging while on works) |
| AirTriggers (shoulder buttons) | Disabled (`initcall_blacklist` for the snt8100fsr driver + `init.airtrigger.disable.rc`). On the test unit the Sentons grip chip never ACKs on I2C with its rails up and reset released, and the ASUS event log shows the same failure on **stock** since 2023 (hardware on that unit). Enabling needs the driver un-blacklisted plus `vendor/etc/grip_fw` + `grip_cal` shipped, and an app to map squeeze/tap events (LineageOS has no AirTrigger UI). Untested on a working unit |

### Untested

Voice calls / VoLTE (test SIM has no voice plan), wired headphones and
microphones, AirTrigger gestures, back OLED, video hardware decode,
AeroActive Cooler buttons (they reach the kernel as key codes 251/252 but Android doesn't map them yet).

### Security caveats

- **SELinux is permissive** (bring-up).
- **/data is not encrypted** (`ro.crypto.state=unsupported`).
- KeyMint / Gatekeeper are the **software** implementations (hardware keymaster not wired up yet).

Treat this as a development / pentest device, not a daily driver for sensitive data.

## Install

Download a package from [Releases](https://github.com/mantarthedarkone/Asus-ROG-Phone-5s-DeviceTree/releases):
`...-vanilla-fastboot.zip` (no Google apps) or `...-gapps-fastboot.zip` (MindTheGapps).

**Before you start**

- Unlocked bootloader. Back up everything: the install **wipes the phone**.
- Stock **WW-33.0210.0210.200** (Android 13) firmware on **slot A**. The ROM
  installs to slot A and uses whatever modem/firmware is there. Safest: on stock,
  update to 33.0210.0210.200, then install the same full package once more
  (Settings > System update > local update), so both slots carry it.
- Android platform-tools (`fastboot`) on your PC. Use the phone's **bottom
  USB-C port** with a data cable (flashing over the side port can stall).
- Back up your own `persist` partition if you can (root): it holds your
  fingerprint calibration, sensor calibration and Wi-Fi MAC.

**Flash**

1. Reboot to the bootloader (power off, then hold Volume Up + Power).
2. Unzip the package and run `./flash-all.sh` (Linux/macOS) or `flash-all.bat`
   (Windows). It checks the images, flashes slot A (boot, vendor_boot, dtbo,
   vbmeta, vbmeta_system, super), wipes data and reboots.
3. The first boot takes a few minutes.

Root: KernelSU v0.9.5 is in the kernel; install the matching manager,
`KernelSU_v0.9.5_11872-release.apk` from the KernelSU GitHub releases. Updates on top of the same build line:
`flash-all --keep` (no wipe).

> These packages are early test builds. Expect bugs, and read *Not working* first.

## Anakin Control

A small system app (`AnakinAura/`, package `org.anakin.aura`) for the ROG-specific
hardware. Open **Anakin Control** from the launcher. Every setting is a persistent
system property, applied by init and restored at boot, so it can also be scripted
with root (`setprop ...`).

### Rear logo

On/off, colour wheel, brightness, colour presets. The logo turns off with the screen.

| Property | Values |
|----------|--------|
| `persist.vendor.anakin.aura.r` / `.g` / `.b` | 0-255 |
| `persist.vendor.anakin.aura.mode` | `1` static, `0` off (set this last, it applies the colour) |

### AeroActive Cooler

Clip the cooler on the **side** USB-C port. The phone switches the port to cooler
mode by itself (`anakin-cooler.sh`); the app shows whether it is connected and the
fan speed in RPM.

| Property | Values |
|----------|--------|
| `persist.vendor.anakin.fan.level` | `0` off, `1`-`4` ASUS presets (duty 50/53/64/67 %), `5` max (100 %) |
| `persist.vendor.anakin.cooler.light` | `1` the cooler light follows the rear logo colour, `0` off, unset = the cooler's own default effect |

Fan level and light are re-applied every time the cooler is attached. The two
cooler buttons are not mapped yet.

### Performance profiles

| Profile | CPU (little / big / prime) | GPU |
|---------|---------------------------|-----|
| Battery saver | capped at 1.50 / 1.77 / 1.90 GHz | capped at 540 MHz |
| Stock | schedutil with Qualcomm's lahaina tuning, up to 1.80 / 2.42 / 2.995 GHz | up to 840 MHz |
| MaxPower | as Stock | up to **850 MHz** (needs the MaxPower kernel, below); 840 MHz on the stock kernel |

Property: `persist.vendor.anakin.perf.profile` = `battery`, `stock` or `maxpower`.
No profile pins clocks at maximum: the governors still scale down when idle.

The CPU can't be overclocked: its frequency table is programmed by signed
Qualcomm firmware, and 2.995 GHz is already the prime core's boost step. The
GPU limit was found on the test unit: 850 MHz is stable, 860-870 MHz hangs the
GPU's management unit, 900 MHz freezes the phone.

### MaxPower kernel (optional)

`boot-MaxPower.img` on the release page is the same KernelSU kernel built from the
kernel repo's `lineage-23.2-oc` branch (`anakin_maxpower_defconfig`), with one
extra 850 MHz GPU step. It is **optional and experimental**; silicon varies, so
850 MHz may not be stable on every phone. Flash it from the bootloader:

```bash
fastboot flash boot_a boot-MaxPower.img
fastboot reboot
```

Then pick **MaxPower** in Anakin Control. If the phone hangs or reboots under load,
flash the `boot.img` from the ROM package back the same way.

## Build

### 1. Get the source

A LineageOS **23.2** checkout (`repo init -u https://github.com/LineageOS/android.git -b lineage-23.2`), plus:

| Path | Repo / branch |
|------|---------------|
| `device/asus/anakin` | this repo, `lineage-23.2` |
| `kernel/asus/sm8350` | [Asus-ROG-Phone-5s-Kernel](https://github.com/mantarthedarkone/Asus-ROG-Phone-5s-Kernel), `lineage-23.2` |
| `vendor/gapps` | `git clone --depth 1 -b baklava https://gitlab.com/MindTheGapps/vendor_gapps.git vendor/gapps` (or build with `ANAKIN_BUILD_GAPPS=false`) |

### 2. Get the blobs (no phone or root needed)

Download the official ASUS firmware for the ROG Phone 5s (WW) **33.0210.0210.200**:
`UL-ASUS_I005_1-ASUS-33.0210.0210.200-1.1.300-2304-user.zip`, then:

```bash
cd device/asus/anakin
./setup-blobs.sh /path/to/UL-ASUS_I005_1-ASUS-33.0210.0210.200-1.1.300-2304-user.zip
```

It fills `vendor/asus/anakin` (blob lists + fixups; edits to stock configs live
as patches in `blob-patches/`) and extracts the stock DTB/DTBO into `prebuilt/`.
No phone-specific data goes into the build: the Wi-Fi MAC comes from each
phone's own persist partition at runtime.

> **Verification status:** a build from blobs extracted this way was compared
> file by file with the tested build: the vendor partition matches (same files,
> configs and symlinks; a few patchelf'd binaries differ only in ELF layout, and
> six unused 32-bit libraries are added). That build itself was **not flashed**.
> Report problems in an issue.

### 3. Build

```bash
source build/envsetup.sh
lunch lineage_anakin-bp4a-userdebug
m bacon
```

Options: `ANAKIN_FINGERPRINT=true` (FP HAL; only on units with a working sensor),
`ANAKIN_CRASHLOOP_HALS=true` (ASUS HALs that crash-loop on LineageOS, for debugging).

Kernel: the tree builds `kernel/asus/sm8350` (`lineage-23.2`, `anakin_qgki_defconfig`),
but **that in-tree kernel currently panics ~7 s into boot** (msm DRM probe). Do not
flash the build's own `boot.img`. The released packages use a boot image with the
tested KernelSU kernel from the kernel repo's `lineage-23.2-stable` branch
(`build_stable.sh`); repack its `Image` into a header-v3 boot image with the
build's ramdisk. Fixing the in-tree kernel is a good place to help.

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
