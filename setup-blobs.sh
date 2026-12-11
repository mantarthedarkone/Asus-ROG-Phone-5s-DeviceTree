#!/bin/bash
#
# SPDX-License-Identifier: Apache-2.0
#
# setup-blobs.sh: fetch everything this device tree needs that cannot live in
# git, from the official ASUS firmware package. No phone or root required.
#
#   vendor/asus/anakin/          <- proprietary blobs (extract-files.py, with
#                                   the fixups and blob-patches/ applied)
#   prebuilt/dtbo.img(.stock)    <- stock DTBO from payload.bin
#   prebuilt/dtb/dtb{0..3}.dtb   <- stock DTBs split out of vendor_boot
#   wifi/wlan_mac.bin            <- Wi-Fi MAC file (yours, or a random one)
#
# Usage (from a LineageOS 23.2 checkout, in device/asus/anakin):
#
#   ./setup-blobs.sh FIRMWARE.zip                       # random local MAC
#   ./setup-blobs.sh FIRMWARE.zip --wlan-mac-adb        # read MAC from a phone
#   ./setup-blobs.sh FIRMWARE.zip --wlan-mac 0A:1B:2C:3D:4E:5F
#
# FIRMWARE.zip is the ASUS WW full package the blob lists are verified against:
#   UL-ASUS_I005_1-ASUS-33.0210.0210.200-1.1.300-2304-user.zip
# (ROG Phone 5s / ZS676KS, Android 13). Other versions may work but are not
# what this tree was tested with.
#
set -euo pipefail

FW_NAME="UL-ASUS_I005_1-ASUS-33.0210.0210.200-1.1.300-2304-user.zip"
FW_SHA256="7d53b6cc78486598e1913ca5a9a48c7292b90527bd9c9ac80dabd5324be14eb4"

MY_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ANDROID_ROOT="$(realpath "$MY_DIR/../../..")"
OTA_EXTRACTOR="$ANDROID_ROOT/prebuilts/extract-tools/linux-x86/bin/ota_extractor"
UNPACK_BOOTIMG="$ANDROID_ROOT/system/tools/mkbootimg/unpack_bootimg.py"

die() { echo "setup-blobs: $*" >&2; exit 1; }
step() { echo; echo "==> $*"; }

[ $# -ge 1 ] || die "usage: $0 FIRMWARE.zip [--wlan-mac-adb | --wlan-mac AA:BB:CC:DD:EE:FF]"
ZIP="$(realpath "$1")"; shift
WLAN_MODE=keep-or-random
WLAN_MAC=""
while [ $# -gt 0 ]; do
    case "$1" in
        --wlan-mac-adb) WLAN_MODE=adb ;;
        --wlan-mac) WLAN_MODE=given; WLAN_MAC="${2:-}"; shift ;;
        *) die "unknown option: $1" ;;
    esac
    shift
done

[ -f "$ZIP" ] || die "firmware zip not found: $ZIP"
[ -x "$OTA_EXTRACTOR" ] || die "missing $OTA_EXTRACTOR (run from a full LineageOS checkout)"
[ -f "$UNPACK_BOOTIMG" ] || die "missing $UNPACK_BOOTIMG"
for t in python3 unzip sha256sum; do
    command -v "$t" >/dev/null || die "missing tool: $t"
done

step "Checking firmware package"
sum="$(sha256sum "$ZIP" | cut -d' ' -f1)"
if [ "$sum" = "$FW_SHA256" ]; then
    echo "OK: $FW_NAME"
else
    echo "WARNING: $(basename "$ZIP") is not the verified $FW_NAME"
    echo "         (sha256 $sum). Continuing, but blobs may differ from the tested build."
fi

step "Extracting proprietary blobs to vendor/asus/anakin"
(cd "$MY_DIR" && PYTHONPATH="$ANDROID_ROOT/tools/extract-utils" python3 ./extract-files.py "$ZIP")

# Extra prebuilt modules (camera deps, IMS, telephony apps, ...) that the
# device makefiles reference by name. Soong needs each Android.bp next to its
# blobs, so they are kept here as *.bp.in and installed after extraction.
VENDOR_DIR="$ANDROID_ROOT/vendor/asus/anakin"
(cd "$MY_DIR/vendor-bp" && find . -name 'Android.bp.in') | while read -r f; do
    dst="$VENDOR_DIR/${f%.in}"
    mkdir -p "$(dirname "$dst")"
    cp "$MY_DIR/vendor-bp/$f" "$dst"
done
echo "installed $(find "$MY_DIR/vendor-bp" -name 'Android.bp.in' | wc -l) extra module files"

step "Extracting stock DTBO and DTBs"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
unzip -q -o "$ZIP" payload.bin -d "$TMP"
for p in dtbo vendor_boot; do
    "$OTA_EXTRACTOR" --payload "$TMP/payload.bin" --output-dir "$TMP" --partitions "$p" >/dev/null
    [ -s "$TMP/$p.img" ] || die "could not extract $p from payload.bin"
done
rm -f "$TMP/payload.bin"
mkdir -p "$MY_DIR/prebuilt/dtb"
cp "$TMP/dtbo.img" "$MY_DIR/prebuilt/dtbo.img"
cp "$TMP/dtbo.img" "$MY_DIR/prebuilt/dtbo.img.stock"
python3 "$UNPACK_BOOTIMG" --boot_img "$TMP/vendor_boot.img" --out "$TMP/vb" >/dev/null
python3 - "$TMP/vb/dtb" "$MY_DIR/prebuilt/dtb" <<'EOF'
import os, struct, sys
data = open(sys.argv[1], "rb").read()
out, i, n = sys.argv[2], 0, 0
for f in os.listdir(out):
    if f.endswith(".dtb"):
        os.remove(os.path.join(out, f))
while i + 8 <= len(data):
    if data[i:i + 4] == b"\xd0\x0d\xfe\xed":          # FDT magic
        size = struct.unpack(">I", data[i + 4:i + 8])[0]
        open(os.path.join(out, f"dtb{n}.dtb"), "wb").write(data[i:i + size])
        i += size; n += 1
    else:
        i += 1
if n == 0:
    sys.exit("no DTBs found in vendor_boot")
print(f"wrote {n} DTBs")
EOF

step "Wi-Fi MAC (wifi/wlan_mac.bin)"
MACFILE="$MY_DIR/wifi/wlan_mac.bin"
write_mac_file() {   # $1 = 12 hex digits for interface 0
    python3 - "$1" "$MACFILE" <<'EOF'
import sys
m0 = int(sys.argv[1], 16)
m1 = m0 ^ (1 << 41)          # second interface: flip the locally-administered bit
fmt = lambda m: f"{m:012X}"
open(sys.argv[2], "w").write(
    f"Intf0MacAddress={fmt(m0)}\nIntf1MacAddress={fmt(m1)}\nEND\n")
EOF
}
case "$WLAN_MODE" in
    adb)
        command -v adb >/dev/null || die "--wlan-mac-adb needs adb"
        raw="$(adb shell cat /vendor/firmware/wlan/qca_cld/wlan_mac.bin 2>/dev/null || true)"
        if ! grep -q '^Intf0MacAddress=' <<<"$raw"; then
            raw="$(adb shell su -c cat /mnt/vendor/persist/wlan_mac.bin 2>/dev/null || true)"
        fi
        grep -q '^Intf0MacAddress=' <<<"$raw" || die "could not read wlan_mac.bin from the phone"
        printf '%s\n' "$raw" | tr -d '\r' > "$MACFILE"
        echo "copied your phone's wlan_mac.bin"
        ;;
    given)
        hex="$(tr -d ':-' <<<"$WLAN_MAC" | tr 'a-f' 'A-F')"
        [[ "$hex" =~ ^[0-9A-F]{12}$ ]] || die "bad MAC: $WLAN_MAC"
        write_mac_file "$hex"
        echo "wrote wlan_mac.bin for $WLAN_MAC"
        ;;
    keep-or-random)
        if [ -s "$MACFILE" ]; then
            echo "keeping existing wifi/wlan_mac.bin"
        else
            hex="$(python3 -c 'import os;b=bytearray(os.urandom(6));b[0]=(b[0]|2)&0xFE;print(b.hex().upper())')"
            write_mac_file "$hex"
            echo "wrote a random locally-administered MAC (use --wlan-mac-adb to keep your own)"
        fi
        ;;
esac

step "Done"
echo "Blobs:    vendor/asus/anakin"
echo "DTB/DTBO: device/asus/anakin/prebuilt"
echo "Wi-Fi:    device/asus/anakin/wifi/wlan_mac.bin (keep it private)"
echo "Next:     source build/envsetup.sh && lunch lineage_anakin-bp4a-userdebug && m bacon"
