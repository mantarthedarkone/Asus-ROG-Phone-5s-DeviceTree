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
    # anakin ships fingerprint.default.so (not fingerprint.lahaina.so)
    'vendor/lib64/hw/fingerprint.default.so': blob_fixup()
        .fix_soname(),
    ('vendor/lib64/libwvhidl.so', 'vendor/lib64/mediadrm/libwvdrmengine.so'): blob_fixup()
        .add_needed('libcrypto_shim.so'),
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
}  # fmt: skip

module = ExtractUtilsModule(
    'anakin',
    'asus',
    add_firmware_proprietary_file=False,
    blob_fixups=blob_fixups,
    lib_fixups=lib_fixups,
    namespace_imports=namespace_imports,
)

if __name__ == '__main__':
    utils = ExtractUtils.device(module)
    utils.run()
