#!/usr/bin/env bash
# Generate IAmTheDarkOne branded bootanimation.zip for anakin (1080x2448).
# Source art: src/logo-light.png (hero from https://iamthedarkone.com/)
# Site palette: bg #0c0d0f, text #c3c9ce / #818a91
#
# Usage (from device tree or anywhere):
#   ./gen-bootanimation.sh
# Requires: ImageMagick (magick/convert), zip, bc
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
SRC_LOGO="${SCRIPT_DIR}/src/logo-light.png"
OUT_ZIP="${SCRIPT_DIR}/bootanimation.zip"
PREVIEW="${SCRIPT_DIR}/preview.png"

W=1080
H=2448
FPS=30
LOGO_H=720
BG='#0c0d0f'

if [[ ! -f "$SRC_LOGO" ]]; then
  echo "missing $SRC_LOGO" >&2
  exit 1
fi

CONVERT=(magick)
if ! command -v magick >/dev/null 2>&1; then
  CONVERT=(convert)
fi

WORKDIR=$(mktemp -d)
trap 'rm -rf "$WORKDIR"' EXIT

"${CONVERT[@]}" "$SRC_LOGO" -resize "x${LOGO_H}" -background none -gravity center \
  "$WORKDIR/logo_scaled.png"

mkframe() {
  local opacity=$1 out=$2
  local alpha
  alpha=$(echo "scale=4; $opacity/100" | bc)
  "${CONVERT[@]}" -size "${W}x${H}" "xc:${BG}" \
    \( "$WORKDIR/logo_scaled.png" -alpha set -channel A -evaluate multiply "$alpha" +channel \) \
    -gravity center -compose over -composite \
    -font DejaVu-Sans-Bold -pointsize 36 -fill '#c3c9ce' \
    -gravity south -annotate +0+180 'IAmTheDarkOne' \
    -font DejaVu-Sans -pointsize 22 -fill '#818a91' \
    -annotate +0+130 'Hope is not a security strategy.' \
    -depth 8 -type TrueColor \
    "$out"
}

mkdir -p "$WORKDIR/part0" "$WORKDIR/part1"

echo "part0: fade-in..."
for i in $(seq 0 29); do
  op=$(echo "scale=0; $i * 100 / 29" | bc)
  mkframe "$op" "$WORKDIR/part0/$(printf '%04d' "$i").png"
done
for i in $(seq 30 44); do
  mkframe 100 "$WORKDIR/part0/$(printf '%04d' "$i").png"
done

echo "part1: breathe loop..."
for i in $(seq 0 29); do
  if [ "$i" -le 14 ]; then
    op=$(echo "scale=0; 85 + $i * 15 / 14" | bc)
  else
    op=$(echo "scale=0; 100 - ($i - 14) * 15 / 15" | bc)
  fi
  mkframe "$op" "$WORKDIR/part1/$(printf '%04d' "$i").png"
done

cat > "$WORKDIR/desc.txt" <<EOF
$W $H $FPS
p 1 0 part0
c 0 0 part1
EOF

rm -f "$OUT_ZIP"
(
  cd "$WORKDIR"
  zip -0 -r -q "$OUT_ZIP" desc.txt part0 part1
)
cp "$WORKDIR/part0/0044.png" "$PREVIEW"

ls -lh "$OUT_ZIP" "$PREVIEW"
echo "Wrote $OUT_ZIP"
