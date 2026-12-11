#!/usr/bin/env -S PYTHONPATH=../../../tools/extract-utils python3
#
# SPDX-FileCopyrightText: 2024 The LineageOS Project
# SPDX-License-Identifier: Apache-2.0
#

from extract_utils.file import File
from extract_utils.fixups_blob import (
    blob_fixup,
    blob_fixups_user_type,
)
from extract_utils.fixups_lib import (
    lib_fixups,
    lib_fixups_user_type,
)
from extract_utils.main import (
    ExtractUtils,
    ExtractUtilsModule,
)

namespace_imports = [
    'hardware/qcom-caf/sm8350',
    'hardware/qcom-caf/wlan',
    'vendor/qcom/opensource/dataservices',
    'vendor/qcom/opensource/display',
]


def lib_fixup_vendor_suffix(lib: str, partition: str, *args, **kwargs):
    return f'{lib}_{partition}' if partition == 'vendor' else None


def lib_fixup_ndk_platform(lib: str, partition: str, *args, **kwargs):
  # Stock vendor bins link *-V1-ndk_platform; Lineage builds *-V1-ndk from AIDL.
    if lib.endswith('-V1-ndk_platform'):
        return lib.replace('-V1-ndk_platform', '-V1-ndk')
    return None


lib_fixups: lib_fixups_user_type = {
    **lib_fixups,
    (
        'com.qualcomm.qti.dpm.api@1.0',
        'libmmosal',
        'vendor.qti.diaghal@1.0',
        'vendor.qti.imsrtpservice@3.0',
    ): lib_fixup_vendor_suffix,
    (
        'android.hardware.light-V1-ndk_platform',
        'android.hardware.power-V1-ndk_platform',
        'android.hardware.vibrator-V1-ndk_platform',
    ): lib_fixup_ndk_platform,
}

blob_fixups: blob_fixups_user_type = {
    # fingerprint.default.so keeps its stock SONAME (libfingerprint.default.so),
    # matching the tested build; FP is off by default (ANAKIN_FINGERPRINT).
    (
        'vendor/lib/mediadrm/libwvdrmengine.so',
        'vendor/lib64/libwvhidl.so',
        'vendor/lib64/mediadrm/libwvdrmengine.so',
    ): blob_fixup()
        .add_needed('libcrypto_shim.so'),
    # NFC eSE: stock links the A13 libbase.
    'vendor/lib64/ese_spi_nxp.so': blob_fixup()
        .replace_needed('libbase.so', 'libbase-v33.so'),
    'vendor/bin/hw/android.hardware.lights-service.qti': blob_fixup()
        .replace_needed(
            'android.hardware.light-V1-ndk_platform.so',
            'android.hardware.light-V1-ndk.so',
        ),
    'vendor/bin/hw/android.hardware.power-service': blob_fixup()
        .replace_needed(
            'android.hardware.power-V1-ndk_platform.so',
            'android.hardware.power-V1-ndk.so',
        ),
    (
        'vendor/bin/hw/vendor.qti.hardware.vibrator.service',
        'vendor/lib64/vendor.qti.hardware.vibrator.impl.so',
    ): blob_fixup()
        .replace_needed(
            'android.hardware.vibrator-V1-ndk_platform.so',
            'android.hardware.vibrator-V1-ndk.so',
        ),
    'vendor/etc/msm_irqbalance.conf': blob_fixup()
        .regex_replace('IGNORED_IRQ=27,23,38$', 'IGNORED_IRQ=27,23,38,115,332'),
    (
        'vendor/lib64/libdpps.so',
        'vendor/lib64/libsnapdragoncolor-manager.so',
    ): blob_fixup()
        .replace_needed('libtinyxml2.so', 'libtinyxml2-v34.so'),
    # WFD native lib still links the removed android.hidl.base@1.0.
    ('system_ext/lib/libwfdnative.so', 'system_ext/lib64/libwfdnative.so'): blob_fixup()
        .remove_needed('android.hidl.base@1.0.so'),
    # HIDL stubs not in tree — drop interface lines so host_init_verifier passes.
    'vendor/etc/init/hostapd.android.rc': blob_fixup()
        .regex_replace(
            r'    interface vendor\.asus\.wifi\.hostapd@1\.0::IAsusHostapd default\n',
            '',
        ),
    'vendor/etc/init/vendor.qti.hardware.auralight@1.0-service.rc': blob_fixup()
        .regex_replace(
            r'    interface vendor\.qti\.hardware\.auralight@1\.0::IAuraLight default\n',
            '',
        ),
    'vendor/etc/init/vendor.qti.hardware.secdisplay@1.0-service.rc': blob_fixup()
        .regex_replace(
            r'    interface vendor\.qti\.hardware\.secdisplay@1\.0::ISecdisplay default\n',
            '',
        ),
    'vendor/etc/init/vendor.qti.hardware.wifi.wifilearner@1.0-service.rc': blob_fixup()
        .regex_replace(
            r'    interface vendor\.qti\.hardware\.wifi\.wifilearner@1\.0::IWifiStats wifiStats\n',
            '',
        ),
    # Mount point is created at runtime; labeling only contents avoids system.img build failure.
    'vendor/etc/selinux/vendor_file_contexts': blob_fixup()
        .regex_replace(r'/batinfo\(/\.\*\)\?', '/batinfo/.*'),
    # Edits to stock text configs live as patches in blob-patches/ (applied on
    # extraction), so no modified proprietary file is kept in this repo.
    # Audio: device/backend tweaks for LineageOS
    'vendor/etc/audio_platform_info.xml': blob_fixup()
        .patch_file('blob-patches/audio_platform_info.xml.patch'),
    # Software gatekeeper is used; QTI one stays disabled
    'vendor/etc/init/android.hardware.gatekeeper@1.0-service-qti.rc': blob_fixup()
        .patch_file('blob-patches/android.hardware.gatekeeper@1.0-service-qti.rc.patch'),
    # Software KeyMint is used; QTI keymaster 4.1 stays disabled
    'vendor/etc/init/android.hardware.keymaster@4.1-service-qti.rc': blob_fixup()
        .patch_file('blob-patches/android.hardware.keymaster@4.1-service-qti.rc.patch'),
    # savelogmtp: oneshot (its SELinux domain is absent)
    'vendor/etc/init/hw/init.asus.debugtool.rc': blob_fixup()
        .patch_file('blob-patches/init.asus.debugtool.rc.patch'),
    # Rename stock wpa_supplicant (Lineage builds its own)
    'vendor/etc/init/hw/init.qcom.rc': blob_fixup()
        .patch_file('blob-patches/init.qcom.rc.patch'),
    # Drop stock audio DLKM bulk modprobe (built-in audio)
    'vendor/etc/init/hw/init.target.rc': blob_fixup()
        .patch_file('blob-patches/init.target.rc.patch'),
    # keymasterd disabled with software KeyMint
    'vendor/etc/init/keymasterd.rc': blob_fixup()
        .patch_file('blob-patches/keymasterd.rc.patch'),
    # qseecomd: stock behaviour, comment only
    'vendor/etc/init/qseecomd.rc': blob_fixup()
        .patch_file('blob-patches/qseecomd.rc.patch'),
    # qseecom HIDL service disabled with software KeyMint
    'vendor/etc/init/vendor.qti.hardware.qseecom@1.0-service.rc': blob_fixup()
        .patch_file('blob-patches/vendor.qti.hardware.qseecom@1.0-service.rc.patch'),
    # Audio mixer paths for the LineageOS audio HAL
    'vendor/etc/mixer_paths.xml': blob_fixup()
        .patch_file('blob-patches/mixer_paths.xml.patch'),
    # VINTF: SKU manifest matching the HALs this tree ships
    'vendor/etc/vintf/manifest_lahaina.xml': blob_fixup()
        .patch_file('blob-patches/manifest_lahaina.xml.patch'),
}  # fmt: skip

module = ExtractUtilsModule(
    'anakin',
    'asus',
    add_firmware_proprietary_file=False,
    blob_fixups=blob_fixups,
    lib_fixups=lib_fixups,
    namespace_imports=namespace_imports,
)
module.add_proprietary_file('proprietary-files-fingerprint.txt').add_copy_files_guard(
    'ANAKIN_FINGERPRINT', 'true'
)
module.add_proprietary_file('proprietary-files-crashloop.txt').add_copy_files_guard(
    'ANAKIN_CRASHLOOP_HALS', 'true'
)

if __name__ == '__main__':
    utils = ExtractUtils.device(module)
    utils.run()
