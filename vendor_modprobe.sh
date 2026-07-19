#! /vendor/bin/sh
#=============================================================================
# anakin: safe vendor_modprobe — load ONLY modules.load (ordered list).
#
# Stock Qualcomm vendor_modprobe.sh parallel-loads every .ko; that races when
# many drivers are =m. We load only names from modules.load.
#
# Search order for modules.load + .ko dir:
#   vendor_dlkm → vendor → vendor_boot ramdisk (/lib/modules)
# so early-init can still load BOOT_KERNEL_MODULES before vendor_dlkm mounts.
#=============================================================================

MODPROBE="/vendor/bin/modprobe"
if [ ! -x "${MODPROBE}" ]; then
    exit 0
fi

LOAD=""
MODDIR=""
for d in /vendor_dlkm/lib/modules /vendor/lib/modules /lib/modules; do
    if [ -f "${d}/modules.load" ]; then
        LOAD="${d}/modules.load"
        MODDIR="${d}"
        break
    fi
done

if [ -z "${LOAD}" ]; then
    exit 0
fi

while IFS= read -r name || [ -n "${name}" ]; do
    name=$(echo "${name}" | tr -d '\r')
    case "${name}" in
        ''|\#*) continue ;;
    esac
    name=${name%.ko}
    ${MODPROBE} -a -b -d "${MODDIR}" "${name}" 2>/dev/null || true
done < "${LOAD}"

exit 0
