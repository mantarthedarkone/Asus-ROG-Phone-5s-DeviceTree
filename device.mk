#
# Copyright (C) 2021-2024 The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#

# Inherit from our proprietary files directory.
# Goodix fingerprint: OFF. Retested 2026-12-09: the TA loads but
# delmar_wakeup returns GF_ERROR_SENSOR_NOT_AVAILABLE (stock logs the same on
# its first wakeup). If the HAL can't register, the framework BiometricScheduler
# retry loop pins system_server/hwservicemanager and drains the battery
# (the HAL registers even when its module open fails with -22).
ANAKIN_FINGERPRINT ?= false

$(call inherit-product, vendor/asus/anakin/anakin-vendor.mk)

# Stock-class heap (avoids system_server OOM with default 16MB growth limit).
$(call inherit-product, frameworks/native/build/phone-xhdpi-6144-dalvik-heap.mk)

# GNSS: ship libgnss + configs (HAL dlopen otherwise fails).
PRODUCT_PACKAGES += \
    libgnss \
    libgnsspps \
    loc_launcher

PRODUCT_COPY_FILES += \
    vendor/asus/anakin/proprietary/vendor/etc/gps.conf:$(TARGET_COPY_OUT_VENDOR)/etc/gps.conf \
    vendor/asus/anakin/proprietary/vendor/etc/izat.conf:$(TARGET_COPY_OUT_VENDOR)/etc/izat.conf \
    vendor/asus/anakin/proprietary/vendor/etc/flp.conf:$(TARGET_COPY_OUT_VENDOR)/etc/flp.conf \
    vendor/asus/anakin/proprietary/vendor/etc/sap.conf:$(TARGET_COPY_OUT_VENDOR)/etc/sap.conf \
    vendor/asus/anakin/proprietary/vendor/etc/lowi.conf:$(TARGET_COPY_OUT_VENDOR)/etc/lowi.conf

# Kernel 5.4 / custom LOCALVERSION: no UFFD GC for dexpreopt.
PRODUCT_ENABLE_UFFD_GC := false

# A/B
$(call inherit-product, $(SRC_TARGET_DIR)/product/virtual_ab_ota/launch_with_vendor_ramdisk.mk)

# Size logical partition images to their content (+reserved), not a fixed size
PRODUCT_USE_DYNAMIC_PARTITION_SIZE := true

# Match stock ASUS A13 (WW-33.0210.0210.200): RO logicals are ext4, not erofs.
# Userdata stays f2fs (stock).
PRODUCT_RO_FILE_SYSTEM := ext4

AB_OTA_POSTINSTALL_CONFIG += \
    RUN_POSTINSTALL_system=true \
    POSTINSTALL_PATH_system=system/bin/otapreopt_script \
    FILESYSTEM_TYPE_system=$(PRODUCT_RO_FILE_SYSTEM) \
    POSTINSTALL_OPTIONAL_system=true

AB_OTA_POSTINSTALL_CONFIG += \
    RUN_POSTINSTALL_vendor=true \
    POSTINSTALL_PATH_vendor=bin/checkpoint_gc \
    FILESYSTEM_TYPE_vendor=$(PRODUCT_RO_FILE_SYSTEM) \
    POSTINSTALL_OPTIONAL_vendor=true

PRODUCT_PACKAGES += \
    checkpoint_gc \
    otapreopt_script

# APEX
$(call inherit-product, $(SRC_TARGET_DIR)/product/updatable_apex.mk)

# Soong namespaces
PRODUCT_SOONG_NAMESPACES += \
    $(LOCAL_PATH) \
    hardware/qcom-caf/sm8350 \
    kernel/asus/sm8350

# Overlays
DEVICE_PACKAGE_OVERLAYS += $(LOCAL_PATH)/overlay

PRODUCT_ENFORCE_RRO_TARGETS := *

PRODUCT_COPY_FILES += \
    frameworks/native/data/etc/android.hardware.opengles.aep.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.opengles.aep.xml \
    frameworks/native/data/etc/android.hardware.vulkan.compute-0.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.vulkan.compute-0.xml \
    frameworks/native/data/etc/android.hardware.vulkan.level-1.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.vulkan.level-1.xml \
    frameworks/native/data/etc/android.hardware.vulkan.version-1_1.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.vulkan.version-1_1.xml

PRODUCT_VENDOR_PROPERTIES += \
    ro.hardware.egl=adreno \
    ro.hardware.vulkan=adreno \
    ro.opengles.version=196610

# SurfaceFlinger timers (2026-12-12). Without an idle timer, adaptive mode
# (min_refresh_rate 0) never drops below the peak rate on a static screen.
# Idle: drop to the lowest allowed mode after 80 ms without new frames;
# touch: go back to the peak for 200 ms on touch; power: peak for 1 s after
# screen on. Values from display.mk, which is not included in the build.
PRODUCT_VENDOR_PROPERTIES += \
    ro.surface_flinger.set_idle_timer_ms=80 \
    ro.surface_flinger.set_touch_timer_ms=200 \
    ro.surface_flinger.set_display_power_timer_ms=1000

# Radio defaults (2026-12-09), matching stock vendor:
# - mobiledata=true: LineageOS otherwise defaults mobile data OFF (no LTE/5G data).
# - default_network 26 = NR/LTE/... (without it Android allowed only 2G/3G: HSPA).
# - multisim dsds as a build default: init.class_main.sh only starts
#   vendor.qcrild2 if persist.radio.multisim.config is already dsds at ~15 s.
#   On the first boot after a wipe it isn't, so IRadio/slot2 never registers
#   and com.android.phone ANR-loops at startup (no SIM, no radio).
PRODUCT_VENDOR_PROPERTIES += \
    ro.telephony.default_network=26,26 \
    persist.radio.multisim.config=dsds \
    persist.vendor.radio.multisim.config=dsds \
    ro.com.android.mobiledata=true \
    ro.com.android.dataroaming=false

# Audio
AUDIO_HAL_DIR := hardware/qcom-caf/sm8350/audio

# AOSP audio HIDL + QTI primary (stock A13 audio@6.0-impl fails TypeConverter on A16).
PRODUCT_PACKAGES += \
    android.hardware.audio.service \
    android.hardware.audio@2.0-impl \
    android.hardware.audio@4.0-impl \
    android.hardware.audio@5.0-impl \
    android.hardware.audio@6.0-impl \
    android.hardware.audio.effect@2.0-impl \
    android.hardware.audio.effect@4.0-impl \
    android.hardware.audio.effect@5.0-impl \
    android.hardware.audio.effect@6.0-impl \
    audio.primary.lahaina \
    audio.r_submix.default \
    audio.usb.default \
    sound_trigger.primary.lahaina

# ADSP/PDR userspace (Soong prebuilts in vendor Android.bp).
# audioadsprpcd comes from CAF sm8350 (do not re-prebuilt).
# libcdsprpc / libjson already soong-packaged elsewhere.
PRODUCT_PACKAGES += \
    audioadsprpcd \
    adsprpcd \
    cdsprpcd \
    pd-mapper \
    libadsprpc \
    libmdsprpc \
    libsdsprpc \
    libqmi_csi \
    libadsp_default_listener \
    libcdsp_default_listener \
    libssc_default_listener

# Modem / BT firmware mount points (fstab.default). Without these dirs on the
# vendor image, init cannot mount modem → /vendor/firmware_mnt missing →
# pd-mapper PDR fails (servloc rc=21) and many FW loads fail (eseservice.mdt).
PRODUCT_PACKAGES += \
    vendor_firmware_mnt_mountpoint \
    vendor_bt_firmware_mountpoint \
    vendor_dsp_mountpoint \
    anakin_asusfw_mountpoint

# Non-ELF configs only (XML / conf / seccomp text).
ANAKIN_ADSP_PROP := vendor/asus/anakin/proprietary/vendor
PRODUCT_COPY_FILES += \
    $(ANAKIN_ADSP_PROP)/etc/audio_policy_configuration.xml:$(TARGET_COPY_OUT_VENDOR)/etc/audio_policy_configuration.xml \
    $(ANAKIN_ADSP_PROP)/etc/audio_policy_volumes.xml:$(TARGET_COPY_OUT_VENDOR)/etc/audio_policy_volumes.xml \
    $(ANAKIN_ADSP_PROP)/etc/default_volume_tables.xml:$(TARGET_COPY_OUT_VENDOR)/etc/default_volume_tables.xml \
    $(ANAKIN_ADSP_PROP)/etc/audio_effects.xml:$(TARGET_COPY_OUT_VENDOR)/etc/audio_effects.xml \
    $(ANAKIN_ADSP_PROP)/etc/audio_effects.conf:$(TARGET_COPY_OUT_VENDOR)/etc/audio_effects.conf \
    $(ANAKIN_ADSP_PROP)/etc/audio_io_policy.conf:$(TARGET_COPY_OUT_VENDOR)/etc/audio_io_policy.conf \
    $(ANAKIN_ADSP_PROP)/etc/audio_platform_info.xml:$(TARGET_COPY_OUT_VENDOR)/etc/audio_platform_info.xml \
    $(ANAKIN_ADSP_PROP)/etc/audio_platform_info_intcodec.xml:$(TARGET_COPY_OUT_VENDOR)/etc/audio_platform_info_intcodec.xml \
    $(ANAKIN_ADSP_PROP)/etc/mixer_paths.xml:$(TARGET_COPY_OUT_VENDOR)/etc/mixer_paths.xml \
    $(ANAKIN_ADSP_PROP)/etc/sound_trigger_mixer_paths.xml:$(TARGET_COPY_OUT_VENDOR)/etc/sound_trigger_mixer_paths.xml \
    $(ANAKIN_ADSP_PROP)/etc/sound_trigger_platform_info.xml:$(TARGET_COPY_OUT_VENDOR)/etc/sound_trigger_platform_info.xml \
    $(ANAKIN_ADSP_PROP)/etc/a2dp_audio_policy_configuration.xml:$(TARGET_COPY_OUT_VENDOR)/etc/a2dp_audio_policy_configuration.xml \
    $(ANAKIN_ADSP_PROP)/etc/r_submix_audio_policy_configuration.xml:$(TARGET_COPY_OUT_VENDOR)/etc/r_submix_audio_policy_configuration.xml \
    $(ANAKIN_ADSP_PROP)/etc/usb_audio_policy_configuration.xml:$(TARGET_COPY_OUT_VENDOR)/etc/usb_audio_policy_configuration.xml \
    $(ANAKIN_ADSP_PROP)/etc/bluetooth_qti_audio_policy_configuration.xml:$(TARGET_COPY_OUT_VENDOR)/etc/bluetooth_qti_audio_policy_configuration.xml \
    $(ANAKIN_ADSP_PROP)/etc/seccomp_policy/codec2.vendor.base-arm.policy:$(TARGET_COPY_OUT_VENDOR)/etc/seccomp_policy/codec2.vendor.base-arm.policy \
    $(ANAKIN_ADSP_PROP)/etc/seccomp_policy/codec2.vendor.ext-arm.policy:$(TARGET_COPY_OUT_VENDOR)/etc/seccomp_policy/codec2.vendor.ext-arm.policy

# The CAF audio HAL reads its configs from /vendor/etc/audio/sku_<sku>/ when
# ro.boot.product.vendor.sku is set (init.qti.qcv.sh sets it to "lahaina").
# Without these the HAL fails "Failed to open mixer_paths.xml", the primary
# module never loads and AudioPolicyManager is null: no sound (2026-12-09).
ANAKIN_AUDIO_SKU_DIR := $(TARGET_COPY_OUT_VENDOR)/etc/audio/sku_lahaina
PRODUCT_COPY_FILES += \
    $(foreach f,mixer_paths.xml audio_platform_info.xml audio_platform_info_intcodec.xml sound_trigger_mixer_paths.xml sound_trigger_platform_info.xml,\
        $(ANAKIN_ADSP_PROP)/etc/$(f):$(ANAKIN_AUDIO_SKU_DIR)/$(f))


# Audio DSP calibration data + QTI HW codec configs (2026-07-19 audio/video fix)
PRODUCT_COPY_FILES += \
    $(ANAKIN_ADSP_PROP)/etc/acdbdata/adsp_avs_config.acdb:$(TARGET_COPY_OUT_VENDOR)/etc/acdbdata/adsp_avs_config.acdb \
    $(ANAKIN_ADSP_PROP)/etc/acdbdata/ZS673KS/ZS673KS_Bluetooth_cal.acdb:$(TARGET_COPY_OUT_VENDOR)/etc/acdbdata/ZS673KS/ZS673KS_Bluetooth_cal.acdb \
    $(ANAKIN_ADSP_PROP)/etc/acdbdata/ZS673KS/ZS673KS_General_cal.acdb:$(TARGET_COPY_OUT_VENDOR)/etc/acdbdata/ZS673KS/ZS673KS_General_cal.acdb \
    $(ANAKIN_ADSP_PROP)/etc/acdbdata/ZS673KS/ZS673KS_Global_cal.acdb:$(TARGET_COPY_OUT_VENDOR)/etc/acdbdata/ZS673KS/ZS673KS_Global_cal.acdb \
    $(ANAKIN_ADSP_PROP)/etc/acdbdata/ZS673KS/ZS673KS_Handset_cal.acdb:$(TARGET_COPY_OUT_VENDOR)/etc/acdbdata/ZS673KS/ZS673KS_Handset_cal.acdb \
    $(ANAKIN_ADSP_PROP)/etc/acdbdata/ZS673KS/ZS673KS_Hdmi_cal.acdb:$(TARGET_COPY_OUT_VENDOR)/etc/acdbdata/ZS673KS/ZS673KS_Hdmi_cal.acdb \
    $(ANAKIN_ADSP_PROP)/etc/acdbdata/ZS673KS/ZS673KS_Headset_cal.acdb:$(TARGET_COPY_OUT_VENDOR)/etc/acdbdata/ZS673KS/ZS673KS_Headset_cal.acdb \
    $(ANAKIN_ADSP_PROP)/etc/acdbdata/ZS673KS/ZS673KS_Speaker_cal.acdb:$(TARGET_COPY_OUT_VENDOR)/etc/acdbdata/ZS673KS/ZS673KS_Speaker_cal.acdb \
    $(ANAKIN_ADSP_PROP)/etc/acdbdata/ZS673KS/ZS673KS_workspaceFile.qwsp:$(TARGET_COPY_OUT_VENDOR)/etc/acdbdata/ZS673KS/ZS673KS_workspaceFile.qwsp \
    $(ANAKIN_ADSP_PROP)/etc/acdbdata/MTP/MTP_Bluetooth_cal.acdb:$(TARGET_COPY_OUT_VENDOR)/etc/acdbdata/MTP/MTP_Bluetooth_cal.acdb \
    $(ANAKIN_ADSP_PROP)/etc/acdbdata/MTP/MTP_General_cal.acdb:$(TARGET_COPY_OUT_VENDOR)/etc/acdbdata/MTP/MTP_General_cal.acdb \
    $(ANAKIN_ADSP_PROP)/etc/acdbdata/MTP/MTP_Global_cal.acdb:$(TARGET_COPY_OUT_VENDOR)/etc/acdbdata/MTP/MTP_Global_cal.acdb \
    $(ANAKIN_ADSP_PROP)/etc/acdbdata/MTP/MTP_Handset_cal.acdb:$(TARGET_COPY_OUT_VENDOR)/etc/acdbdata/MTP/MTP_Handset_cal.acdb \
    $(ANAKIN_ADSP_PROP)/etc/acdbdata/MTP/MTP_Hdmi_cal.acdb:$(TARGET_COPY_OUT_VENDOR)/etc/acdbdata/MTP/MTP_Hdmi_cal.acdb \
    $(ANAKIN_ADSP_PROP)/etc/acdbdata/MTP/MTP_Headset_cal.acdb:$(TARGET_COPY_OUT_VENDOR)/etc/acdbdata/MTP/MTP_Headset_cal.acdb \
    $(ANAKIN_ADSP_PROP)/etc/acdbdata/MTP/MTP_Speaker_cal.acdb:$(TARGET_COPY_OUT_VENDOR)/etc/acdbdata/MTP/MTP_Speaker_cal.acdb \
    $(ANAKIN_ADSP_PROP)/etc/acdbdata/MTP/MTP_workspaceFile.qwsp:$(TARGET_COPY_OUT_VENDOR)/etc/acdbdata/MTP/MTP_workspaceFile.qwsp \
    $(ANAKIN_ADSP_PROP)/etc/acdbdata/nn_vad_models/fai_3.0.0_0.0_eai_1.00.pmd:$(TARGET_COPY_OUT_VENDOR)/etc/acdbdata/nn_vad_models/fai_3.0.0_0.0_eai_1.00.pmd \
    $(ANAKIN_ADSP_PROP)/etc/acdbdata/nn_vad_models/fai__3.0.0_0.0__eai_1.10.pmd:$(TARGET_COPY_OUT_VENDOR)/etc/acdbdata/nn_vad_models/fai__3.0.0_0.0__eai_1.10.pmd \
    $(ANAKIN_ADSP_PROP)/etc/media_codecs.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs.xml \
    $(ANAKIN_ADSP_PROP)/etc/media_codecs_lahaina.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs_lahaina.xml \
    $(ANAKIN_ADSP_PROP)/etc/media_codecs_performance_lahaina.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs_performance_lahaina.xml \
    $(ANAKIN_ADSP_PROP)/etc/media_codecs_c2.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs_c2.xml

# ACDB loader stack (Soong prebuilts in vendor Android.bp)
PRODUCT_PACKAGES += \
    libacdbloader \
    libaudcal \
    libacdb-fts \
    libacdbrtac \
    libadiertac

# Wi-Fi: stock libwifi-hal + AOSP wpa_supplicant. wlan_mac.bin is a symlink to
# each phone's own factory file (/vendor/factory -> /mnt/vendor/persist), made in
# Android.mk, so no MAC address ships in the build.
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/init/init.anakin.wifi.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/init.anakin.wifi.rc \
    vendor/asus/anakin/proprietary/vendor/etc/wifi/wpa_supplicant_overlay.conf:$(TARGET_COPY_OUT_VENDOR)/etc/wifi/wpa_supplicant_overlay.conf \
    vendor/asus/anakin/proprietary/vendor/etc/wifi/p2p_supplicant_overlay.conf:$(TARGET_COPY_OUT_VENDOR)/etc/wifi/p2p_supplicant_overlay.conf \
    vendor/asus/anakin/proprietary/vendor/etc/wifi/vendor_cmd.xml:$(TARGET_COPY_OUT_VENDOR)/etc/wifi/vendor_cmd.xml \
    vendor/asus/anakin/proprietary/vendor/etc/wifi/icm.conf:$(TARGET_COPY_OUT_VENDOR)/etc/wifi/icm.conf \
    vendor/asus/anakin/proprietary/vendor/etc/wifi/fstman.ini:$(TARGET_COPY_OUT_VENDOR)/etc/wifi/fstman.ini

PRODUCT_PACKAGES += \
    cnss-daemon \
    wpa_supplicant \
    wpa_supplicant.conf \
    hostapd

# Hotspot: the stock HIDL hostapd@1.2 prebuilt (vendor/asus) replaces the
# source module, so its init rc + VINTF fragment never got installed and
# Wi-Fi said "No HIDL or AIDL service available for hostapd" (2026-12-09).
# (VINTF entries: DEVICE_MANIFEST_FILE in BoardConfig.mk, then
# gen_lahaina_manifest.py merges them into manifest_lahaina.xml.)
PRODUCT_COPY_FILES += \
    vendor/asus/anakin/proprietary/vendor/etc/init/hostapd.android.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/hostapd.anakin.rc

# wpa_supplicant.conf is the template wpa_supplicant copies into
# /data/vendor/wifi/wpa/ on first use. Without it, Wi-Fi never turns on after a
# data wipe ("Conf file does not exist"); old installs only worked because the
# copy already existed in /data (2026-12-09).

# RIL (Soong prebuilts in vendor Android.bp)
# Preserve the previously tested leave-FTM workaround in rebuilt images.
# This does not solve the separate OFFLINE -> ONLINE failure.
PRODUCT_PACKAGES += dms_set_online
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/init/init.anakin.dms_leave_ftm.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/init.anakin.dms_leave_ftm.rc

PRODUCT_PACKAGES += \
    rmt_storage \
    tftp_server \
    netmgrd \
    port-bridge \
    time_daemon \
    pm-service \
    pm-proxy \
    libqrtr \
    libqsocket \
    libnlnetmgr \
    libnetmgr_common \
    libcneapiclient

PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/rootdir/bin/parse.simcode.sh:$(TARGET_COPY_OUT_VENDOR)/bin/parse.simcode.sh \
    $(LOCAL_PATH)/rootdir/bin/country.sh:$(TARGET_COPY_OUT_VENDOR)/bin/country.sh

PRODUCT_COPY_FILES += \
    vendor/asus/anakin/proprietary/vendor/etc/seccomp_policy/qcrilnr@2.0.policy:$(TARGET_COPY_OUT_VENDOR)/etc/seccomp_policy/qcrilnr@2.0.policy \
    vendor/asus/anakin/proprietary/vendor/etc/seccomp_policy/imsrtp.policy:$(TARGET_COPY_OUT_VENDOR)/etc/seccomp_policy/imsrtp.policy \
    vendor/asus/anakin/proprietary/vendor/bin/init.class_main.sh:$(TARGET_COPY_OUT_VENDOR)/bin/init.class_main.sh \
    vendor/asus/anakin/proprietary/vendor/bin/init.qcom.sh:$(TARGET_COPY_OUT_VENDOR)/bin/init.qcom.sh \
    vendor/asus/anakin/proprietary/vendor/bin/init.qcom.early_boot.sh:$(TARGET_COPY_OUT_VENDOR)/bin/init.qcom.early_boot.sh \
    vendor/asus/anakin/proprietary/vendor/bin/init.qcom.post_boot.sh:$(TARGET_COPY_OUT_VENDOR)/bin/init.qcom.post_boot.sh \
    vendor/asus/anakin/proprietary/vendor/bin/init.kernel.post_boot.sh:$(TARGET_COPY_OUT_VENDOR)/bin/init.kernel.post_boot.sh \
    vendor/asus/anakin/proprietary/vendor/bin/init.kernel.post_boot-lahaina.sh:$(TARGET_COPY_OUT_VENDOR)/bin/init.kernel.post_boot-lahaina.sh \
    vendor/asus/anakin/proprietary/vendor/bin/init.qcom.class_core.sh:$(TARGET_COPY_OUT_VENDOR)/bin/init.qcom.class_core.sh \
    vendor/asus/anakin/proprietary/vendor/bin/init.qcom.efs.sync.sh:$(TARGET_COPY_OUT_VENDOR)/bin/init.qcom.efs.sync.sh \
    vendor/asus/anakin/proprietary/vendor/bin/init.mdm.sh:$(TARGET_COPY_OUT_VENDOR)/bin/init.mdm.sh \
    vendor/asus/anakin/proprietary/vendor/etc/data/dsi_config.xml:$(TARGET_COPY_OUT_VENDOR)/etc/data/dsi_config.xml \
    vendor/asus/anakin/proprietary/vendor/etc/data/netmgr_config.xml:$(TARGET_COPY_OUT_VENDOR)/etc/data/netmgr_config.xml \
    vendor/asus/anakin/proprietary/vendor/etc/qcril_database/qcrilNr.db:$(TARGET_COPY_OUT_VENDOR)/etc/qcril_database/qcrilNr.db \
    vendor/asus/anakin/proprietary/vendor/etc/qcril_database/upgrade/config/6.0_config.sql:$(TARGET_COPY_OUT_VENDOR)/etc/qcril_database/upgrade/config/6.0_config.sql \
    vendor/asus/anakin/proprietary/vendor/etc/qcril_database/upgrade/config/7.0_config.sql:$(TARGET_COPY_OUT_VENDOR)/etc/qcril_database/upgrade/config/7.0_config.sql \
    vendor/asus/anakin/proprietary/vendor/etc/qcril_database/upgrade/config/8.0_config.sql:$(TARGET_COPY_OUT_VENDOR)/etc/qcril_database/upgrade/config/8.0_config.sql \
    vendor/asus/anakin/proprietary/vendor/etc/qcril_database/upgrade/other/0_initial_qcrilnr.sql:$(TARGET_COPY_OUT_VENDOR)/etc/qcril_database/upgrade/other/0_initial_qcrilnr.sql \
    vendor/asus/anakin/proprietary/vendor/etc/qcril_database/upgrade/other/1_version_intro_qcrilnr.sql:$(TARGET_COPY_OUT_VENDOR)/etc/qcril_database/upgrade/other/1_version_intro_qcrilnr.sql \
    vendor/asus/anakin/proprietary/vendor/etc/qcril_database/upgrade/other/2_version_add_wps_config_qcrilnr.sql:$(TARGET_COPY_OUT_VENDOR)/etc/qcril_database/upgrade/other/2_version_add_wps_config_qcrilnr.sql \
    vendor/asus/anakin/proprietary/vendor/etc/qcril_database/upgrade/other/3_version_update_wps_config_qcrilnr.sql:$(TARGET_COPY_OUT_VENDOR)/etc/qcril_database/upgrade/other/3_version_update_wps_config_qcrilnr.sql \
    vendor/asus/anakin/proprietary/vendor/etc/qcril_database/upgrade/other/4_version_update_ecc_table_qcrilnr.sql:$(TARGET_COPY_OUT_VENDOR)/etc/qcril_database/upgrade/other/4_version_update_ecc_table_qcrilnr.sql \
    vendor/asus/anakin/proprietary/vendor/etc/qcril_database/upgrade/other/5_version_update_ecc_table_qcrilnr.sql:$(TARGET_COPY_OUT_VENDOR)/etc/qcril_database/upgrade/other/5_version_update_ecc_table_qcrilnr.sql \
    vendor/asus/anakin/proprietary/vendor/etc/qcril_database/upgrade/other/6_version_change_property_table_qcrilnr.sql:$(TARGET_COPY_OUT_VENDOR)/etc/qcril_database/upgrade/other/6_version_change_property_table_qcrilnr.sql \
    vendor/asus/anakin/proprietary/vendor/etc/qcril_database/upgrade/other/7_version_update_ecc_table_qcrilnr.sql:$(TARGET_COPY_OUT_VENDOR)/etc/qcril_database/upgrade/other/7_version_update_ecc_table_qcrilnr.sql \
    vendor/asus/anakin/proprietary/vendor/etc/qcril_database/upgrade/other/8_version_update_ecc_table.sql:$(TARGET_COPY_OUT_VENDOR)/etc/qcril_database/upgrade/other/8_version_update_ecc_table.sql
# librmnetctl: opensource (dataservices/rmnetctl) — not proprietary prebuilt.

# Fingerprint (stock Goodix 2.1). Do NOT PRODUCT_COPY_FILES the .rc — the
# vendor prebuilt already installs it via init_rc (duplicate → kati override).
ifeq ($(ANAKIN_FINGERPRINT),true)
PRODUCT_COPY_FILES += \
    frameworks/native/data/etc/android.hardware.fingerprint.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.fingerprint.xml \
    $(LOCAL_PATH)/init/init.goodixfp.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/init.goodixfp.rc

PRODUCT_PACKAGES += \
    android.hardware.biometrics.fingerprint@2.1-service

DEVICE_PACKAGE_OVERLAYS += $(LOCAL_PATH)/overlay-fingerprint
endif

# fstab in vendor_ramdisk (first-stage needs it before /vendor is mounted).
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/init/fstab.default:$(TARGET_COPY_OUT_VENDOR)/etc/fstab.emmc \
    $(LOCAL_PATH)/init/fstab.default:$(TARGET_COPY_OUT_VENDOR_RAMDISK)/first_stage_ramdisk/fstab.default \
    $(LOCAL_PATH)/init/fstab.default:$(TARGET_COPY_OUT_VENDOR_RAMDISK)/first_stage_ramdisk/fstab.emmc \
    $(LOCAL_PATH)/init/init.cnss-daemon.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/init.cnss-daemon.rc \
    $(LOCAL_PATH)/init/init.airtrigger.disable.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/init.airtrigger.disable.rc \
    $(LOCAL_PATH)/init/init.qti-hal-bringup.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/init.qti-hal-bringup.rc \
    $(LOCAL_PATH)/init/init.anakin.modules.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/init.anakin.modules.rc \
    $(LOCAL_PATH)/vendor_modprobe.sh:$(TARGET_COPY_OUT_VENDOR)/bin/vendor_modprobe.sh

PRODUCT_COPY_FILES += \
    $(ANAKIN_ADSP_PROP)/etc/configstore/vpp.configstore.xml:$(TARGET_COPY_OUT_VENDOR)/etc/configstore/vpp.configstore.xml \
    $(ANAKIN_ADSP_PROP)/etc/configstore/wigig.xml:$(TARGET_COPY_OUT_VENDOR)/etc/configstore/wigig.xml \
    $(ANAKIN_ADSP_PROP)/etc/perf/commonresourceconfigs.xml:$(TARGET_COPY_OUT_VENDOR)/etc/perf/commonresourceconfigs.xml \
    $(ANAKIN_ADSP_PROP)/etc/perf/perfboostsconfig.xml:$(TARGET_COPY_OUT_VENDOR)/etc/perf/perfboostsconfig.xml \
    $(ANAKIN_ADSP_PROP)/etc/perf/perfconfigstore.xml:$(TARGET_COPY_OUT_VENDOR)/etc/perf/perfconfigstore.xml \
    $(ANAKIN_ADSP_PROP)/etc/perf/targetconfig.xml:$(TARGET_COPY_OUT_VENDOR)/etc/perf/targetconfig.xml \
    $(ANAKIN_ADSP_PROP)/etc/perf/targetresourceconfigs.xml:$(TARGET_COPY_OUT_VENDOR)/etc/perf/targetresourceconfigs.xml

PRODUCT_PACKAGES += \
    libqti-perfd \
    libqti-iopd \
    libperfioctl \
    libthermalclient

PRODUCT_PACKAGES += \
    qseecomd \
    libdrmfs

# Radio stage: qseecomd's dlopen()ed listener libs (it exited 255 without
# librpmb.so). Stock starts qseecomd at init; see vendor .../qseecomd.rc.
PRODUCT_PACKAGES += \
    anakin_librpmb anakin_libssd anakin_libspl anakin_libqisl \
    anakin_libops anakin_libdrmtime anakin_libGPreqcancel

# Radio stage: ssgtzd's TA list (loads the tzsc/qwes secure-channel TAs the
# modem talks to; without it ssgtzd loads nothing) + the ssgqmigd gateway.
PRODUCT_PACKAGES += anakin_ssgqmigd
PRODUCT_COPY_FILES += \
    vendor/asus/anakin/proprietary/vendor/etc/ssg/ta_config.json:$(TARGET_COPY_OUT_VENDOR)/etc/ssg/ta_config.json \
    vendor/asus/anakin/proprietary/vendor/etc/ssg/tz_whitelist.json:$(TARGET_COPY_OUT_VENDOR)/etc/ssg/tz_whitelist.json

# Soft KeyMint/gatekeeper until qseecomd/RPMB + QTI keymaster work.
PRODUCT_PACKAGES += \
    android.hardware.security.keymint-service \
    android.hardware.gatekeeper@1.0-service.software

PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/init/init.soft-keymint.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/init.soft-keymint.rc \
    $(LOCAL_PATH)/init/init.anakin.aura.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/init.anakin.aura.rc \
    $(LOCAL_PATH)/init/init.anakin.perf.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/init.anakin.perf.rc \
    $(LOCAL_PATH)/init/init.anakin.cooler.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/init.anakin.cooler.rc \
    $(LOCAL_PATH)/rootdir/bin/anakin-cooler.sh:$(TARGET_COPY_OUT_VENDOR)/bin/anakin-cooler.sh \
    $(LOCAL_PATH)/init/init.boot-breadcrumbs.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/init.boot-breadcrumbs.rc

TARGET_SURFACEFLINGER_UDFPS_LIB := //$(LOCAL_PATH):libudfps_extension.anakin

PRODUCT_PACKAGES += \
    android.hardware.boot-service.qti \
    android.hardware.boot-service.qti.recovery

# Camera
PRODUCT_COPY_FILES += \
    frameworks/native/data/etc/android.hardware.camera.flash-autofocus.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.camera.flash-autofocus.xml \
    frameworks/native/data/etc/android.hardware.camera.front.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.camera.front.xml \
    frameworks/native/data/etc/android.hardware.camera.full.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.camera.full.xml \
    frameworks/native/data/etc/android.hardware.camera.raw.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.camera.raw.xml

$(call inherit-product, hardware/qcom-caf/sm8350/display/config/display-product.mk)

# Required for QTI HWC at API 30+ (not auto-pulled).
PRODUCT_PACKAGES += \
    vndservicemanager \
    vndservice

PRODUCT_COPY_FILES += \
    frameworks/native/data/etc/android.hardware.touchscreen.multitouch.jazzhand.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.touchscreen.multitouch.jazzhand.xml

# LiveDisplay / FastCharge / Touch / Vibrator / sensors.anakin / audio_amplifier:
# no sources exist in the recovered trees. Earlier builds used
# ALLOW_MISSING_DEPENDENCIES=true, which silently skipped them, so shipped
# images never contained them. Re-add only together with their sources.

# Health
PRODUCT_PACKAGES += \
    android.hardware.health-service.qti \
    android.hardware.health-service.qti_recovery

# Init (init.asus.rc / init.asus.usb.rc / init.target.rc ship as stock blobs
# via PRODUCT_COPY_FILES in anakin-vendor.mk)
PRODUCT_PACKAGES += \
    fstab.default

PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/init/ueventd.anakin.rc:$(TARGET_COPY_OUT_VENDOR)/etc/ueventd.rc

PRODUCT_PACKAGES += \
    android.hardware.lights-service.qti

PRODUCT_COPY_FILES += \
    frameworks/av/media/libstagefright/data/media_codecs_google_audio.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs_google_audio.xml \
    frameworks/av/media/libstagefright/data/media_codecs_google_c2.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs_google_c2.xml \
    frameworks/av/media/libstagefright/data/media_codecs_google_c2_audio.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs_google_c2_audio.xml \
    frameworks/av/media/libstagefright/data/media_codecs_google_c2_video.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs_google_c2_video.xml \
    frameworks/av/media/libstagefright/data/media_codecs_google_telephony.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs_google_telephony.xml \
    frameworks/av/media/libstagefright/data/media_codecs_google_video.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs_google_video.xml

# Vibrator: QTI AIDL HAL (source, vendor/qcom/opensource/vibrator) drives the
# pm8350b qcom-hv-haptics / aw8697. Without it Android reports
# "No vibrator found" (2026-12-09). Ships its own rc + VINTF fragment.
PRODUCT_PACKAGES += vendor.qti.hardware.vibrator.service

# NFC: stock NXP PN553 HAL (android.hardware.nfc@1.2-service, which also
# registers vendor.nxp.nxpnfc@2.0 + nxpnfclegacy@1.0; VINTF entries come from
# manifest_lahaina.xml). The binary + libs were already in the image; stage 3
# (2026-12-09) adds its rc and the NXP configs.
PRODUCT_COPY_FILES += \
    vendor/asus/anakin/proprietary/vendor/etc/init/android.hardware.nfc@1.2-service.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/android.hardware.nfc@1.2-service.anakin.rc \
    vendor/asus/anakin/proprietary/vendor/etc/libnfc-nci.conf:$(TARGET_COPY_OUT_VENDOR)/etc/libnfc-nci.conf \
    vendor/asus/anakin/proprietary/vendor/etc/libnfc-nxp.conf:$(TARGET_COPY_OUT_VENDOR)/etc/libnfc-nxp.conf \
    vendor/asus/anakin/proprietary/vendor/etc/libnfc-nxp_RF.conf:$(TARGET_COPY_OUT_VENDOR)/etc/libnfc-nxp_RF.conf \
    frameworks/native/data/etc/android.hardware.nfc.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.nfc.xml \
    frameworks/native/data/etc/android.hardware.nfc.hce.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.nfc.hce.xml

PRODUCT_USE_DYNAMIC_PARTITIONS := true

PRODUCT_PACKAGES += \
    android.hardware.power-service-qti

PRODUCT_PACKAGES += \
    android.hardware.sensors-service.multihal

PRODUCT_SHIPPING_API_LEVEL := 30

# Custom kernel LOCALVERSION — skip kernel FCM level enforcement.
PRODUCT_OTA_ENFORCE_VINTF_KERNEL_REQUIREMENTS := false

PRODUCT_PROPERTY_OVERRIDES += \
    ro.hardware.fingerprint=goodixfp \
    persist.sys.fp.navigation=1

PRODUCT_DEFAULT_PROPERTY_OVERRIDES += \
    ro.hardware.fingerprint=goodixfp

# Update Engine
PRODUCT_PACKAGES += \
    update_engine \
    update_engine_sideload \
    update_verifier

# USB
PRODUCT_COPY_FILES += \
    frameworks/native/data/etc/android.hardware.usb.accessory.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.usb.accessory.xml \
    frameworks/native/data/etc/android.hardware.usb.host.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.usb.host.xml

PRODUCT_PACKAGES += \
    android.hardware.usb-service.qti

# WiFi
PRODUCT_COPY_FILES += \
    frameworks/native/data/etc/android.hardware.wifi.aware.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.wifi.aware.xml \
    frameworks/native/data/etc/android.hardware.wifi.direct.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.wifi.direct.xml \
    frameworks/native/data/etc/android.hardware.wifi.passpoint.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.wifi.passpoint.xml \
    frameworks/native/data/etc/android.hardware.wifi.rtt.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.wifi.rtt.xml \
    frameworks/native/data/etc/android.hardware.wifi.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.wifi.xml

# Soong config for the QTI display UDFPS path
SOONG_CONFIG_NAMESPACES += qtidisplay
SOONG_CONFIG_qtidisplay += udfps
SOONG_CONFIG_qtidisplay_udfps := true

# ROLLBACK 2026-12-09: the stock-extras.mk + SKU manifest build hung at the
# ASUS logo; tree saved in build-logs/sku-attempt-20261208. Re-add in stages.
# Stock vendor daemons (radio/data/IMS/diag) started by stock init rcs; module
# definitions in vendor/asus/anakin/proprietary/vendor/{bin,lib64}/Android.bp.
# ipacm omitted: the source build segfaults at start on this kernel and the
# stock blob clashes with that module; init disables a missing binary.
PRODUCT_PACKAGES += \
    anakin_adpl anakin_cnd anakin_diag-router anakin_dpmQmiMgr \
    anakin_feature_enabler_client anakin_imsdaemon anakin_ims_rtp_daemon \
    anakin_ipacm-diag anakin_irsc_util anakin_mutualex \
    anakin_qcom-system-daemon anakin_qmipriod anakin_qrtr-ns anakin_qti \
    anakin_refresh_mbn anakin_shsusrd anakin_ssgtzd \
    anakin_libminksocket anakin_lib-imsdpl \
    anakin_lib-rtpcommon anakin_lib-rtpcore anakin_lib-rtpsl \
    anakin_libqcmaputils anakin_libdpmqmihal anakin_libsubsystem_control \
    anakin_libqmi_legacy \
    libcurl.vendor

# Radio: modem remote-filesystem links (tftp_server serves the modem's
# readwrite/persist and readonly MCFG paths through /vendor/rfs/msm/mpss).
PRODUCT_PACKAGES += \
    rfs_msm_mpss_hlos_symlink \
    rfs_msm_mpss_ramdumps_symlink \
    rfs_msm_mpss_readonly_firmware_symlink \
    rfs_msm_mpss_readonly_vendor_firmware_symlink \
    rfs_msm_mpss_readwrite_symlink \
    rfs_msm_mpss_shared_symlink

# Stage 1: SKU script (sets ro.boot.product.vendor.sku=lahaina as on stock/GSI).
PRODUCT_PACKAGES += anakin_init.qti.qcv.sh

# Stage 2: camera provider start-up (stock rc; installed under a distinct
# name because AOSP's same-named provider module leaks an install rule for
# the original rc path). Declared in the generated manifest_lahaina.xml.
PRODUCT_COPY_FILES += \
    vendor/asus/anakin/proprietary/vendor/etc/init/android.hardware.camera.provider@2.4-service_64.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/android.hardware.camera.provider@2.4-service_64.anakin.rc

# Stage 2: stock CamX blobs (camera libs/components/sensor modules/configs)
# that no extracted module shipped. Regenerate with
#   python3 device/asus/anakin/tools/gen_camera_blobs.py
$(call inherit-product, $(LOCAL_PATH)/camera-blobs.mk)
$(call inherit-product, $(LOCAL_PATH)/sensors-blobs.mk)

# Stage 2: deps of the stock camera provider support libs (stock prebuilts in
# vendor/asus/anakin/proprietary/vendor/Android.bp replace the AOSP builds).
PRODUCT_PACKAGES += \
    camera.device@3.6-external-impl \
    android.hardware.camera.device@3.6.vendor \
    libexif.vendor \
    libjpeg.vendor \
    libyuv.vendor

PRODUCT_COPY_FILES += \
    vendor/asus/anakin/proprietary/vendor/etc/media_codecs_vendor_audio.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs_vendor_audio.xml

# Rear ROG logo colour picker (writes aura_sync, persists via init.anakin.aura.rc)
PRODUCT_PACKAGES += \
    AnakinAura
