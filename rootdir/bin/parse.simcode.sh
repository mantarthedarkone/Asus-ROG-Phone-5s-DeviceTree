#!/vendor/bin/sh
# Sync SIM CODE with modem / multisim config (ASUS factory SIMCODE).
# Stock only matches exact "S1"/"S2"; factory often has "S2ER2" etc.

LOG_TAG="simcode"

if [ -f /vendor/factory/SIMCODE ]; then
    SIMCODE=$(cat /vendor/factory/SIMCODE | tr -d '\r\n' | tr '[:lower:]' '[:upper:]')
    case "$SIMCODE" in
        S1*)
            setprop persist.vendor.radio.multisim.config none
            ;;
        S2*|S3*)
            setprop persist.vendor.radio.multisim.config dsds
            ;;
    esac
fi
