#
# Copyright (C) 2021-2024 The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#

# Inherit from our proprietary files directory.
$(call inherit-product, vendor/asus/anakin/anakin-vendor.mk)

# Dalvik heap — stock WW-A13 anakin (17GB RAM class). Without these, ART
# defaults to a 16MB growth limit and system_server OOMs in a boot loop
# (WebViewZygote / BootReceiver / AMS). Stock only set growthlimit via
# vendor.display.lcd_density=560/640 triggers that never fire on LOS.
$(call inherit-product, frameworks/native/build/phone-xhdpi-6144-dalvik-heap.mk)

# GNSS stack fix: HAL crashes in Gnss() ctor with
#   dlopen failed: library "libgnss.so" not found
# (tombstone: android.hardware.gnss@2.1-impl-qti.so). Keep service + VINTF;
# ship missing libs/configs so the service can register and framework
# getService() succeeds (avoids 65s main-thread wait/Watchdog).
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

# IAmTheDarkOne 5.4 (QGKI or monothlic) — not stock android12-5.4 GKI naming;
# 5.4 lacks MREMAP_DONTUNMAP unless backported. Dexpreopt cannot infer UFFD GC
# from a custom LOCALVERSION (e.g. 5.4.241-IAmTheDarkOne-qgki-...).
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

# Adreno / GLES — EGL loader needs ro.hardware.egl=adreno and
# /vendor/lib{,64}/egl/libEGL_adreno.so (PRODUCT_PACKAGES via anakin-vendor.mk).
# Without these, zygote + SurfaceFlinger abort:
#   "couldn't find an OpenGL ES implementation"
PRODUCT_COPY_FILES += \
    frameworks/native/data/etc/android.hardware.opengles.aep.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.opengles.aep.xml \
    frameworks/native/data/etc/android.hardware.vulkan.compute-0.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.vulkan.compute-0.xml \
    frameworks/native/data/etc/android.hardware.vulkan.level-1.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.vulkan.level-1.xml \
    frameworks/native/data/etc/android.hardware.vulkan.version-1_1.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.vulkan.version-1_1.xml

PRODUCT_VENDOR_PROPERTIES += \
    ro.hardware.egl=adreno \
    ro.hardware.vulkan=adreno \
    ro.opengles.version=196610

# Audio
AUDIO_HAL_DIR := hardware/qcom-caf/sm8350/audio

# Stock WW-A13 audio@*-impl / audio.service prebuilts crash on LOS 23:
#   android.hardware.audio.service: "Could not register Audio Core API"
# Cause: stock audio@6.0-impl.so unresolved
#   TypeConverter<Input/OutputDeviceTraits>::mTable
# Modern libmedia_helper no longer exports those (device tables moved to
# audio_*_to/from_string). Prefer AOSP HIDL passthrough + keep QTI primary.
# vendor/asus/anakin/Android.bp sets prefer:false on the stock prebuilts so
# these source modules win (same module names as anakin-vendor.mk packages).
PRODUCT_PACKAGES += \
    android.hardware.audio.service \
    android.hardware.audio@6.0-impl \
    android.hardware.audio.effect@6.0-impl \
    audio.primary.lahaina \
    audio.r_submix.default \
    audio.usb.default \
    audio_amplifier.lahaina \
    sound_trigger.primary.lahaina

# ADSP / PDR userspace for ALSA sound-card bring-up.
# Without pd-mapper + adsprpcd, audio_notifier PDR stays UNINIT → APR never
# gets SERVICE_UP → of_platform_populate never creates lahaina-asoc-snd →
# /proc/asound/cards empty → AudioService blocks bootanim.
#
# ELFs must be soong modules (cc_prebuilt_*), not PRODUCT_COPY_FILES.
# Modules live at end of vendor/asus/anakin/Android.bp (manual ADSP block).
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
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/mountpoints/keep:$(TARGET_COPY_OUT_VENDOR)/firmware_mnt/.keep \
    $(LOCAL_PATH)/mountpoints/keep:$(TARGET_COPY_OUT_VENDOR)/bt_firmware/.keep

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

# Wi-Fi: stock android.hardware.wifi@1.0-service + matching stock libwifi-hal.
# AOSP-rebuilt libwifi-hal (BOARD_WLAN_DEVICE=qcwcn is already set) does not
# populate the function table the stock HAL expects → CHECK abort on
# configureChip. Live test: stock libwifi-hal.so → wlan.driver.status=ok.
# wpa_supplicant: use AOSP source (stock blob needs removed OpenSSL sk_dup).
# Wi-Fi: only the stock libwifi-hal prebuilt is force-installed (it carries the
# vendor function table the stock wifi@1.0-service needs; the qcwcn-built one
# leaves wifi_initialize unset -> CHECK abort on configureChip). It installs as
# a shared_libs dep of the wifi@1.0-service prebuilt, so it isn't named here.
# libwifi-hal-qcom / -ctrl / libcld80211 come from qcwcn SOURCE (their names
# collide with prebuilts across namespaces -> kati "already defined"; see the
# note in vendor/asus/anakin/Android.bp).
#
# wlan_mac.bin: qcacld request_firmware("wlan/qca_cld/wlan/wlan_mac.bin").
# Symlinks to /vendor/factory are NOT followed → "NV MAC not provisioned" →
# default multicast MAC → hdd_open_adapter fails → no wlan0. Ship a real file.
#
# Stock p2p/overlay confs + vendor_cmd. Do NOT PRODUCT_COPY:
#   - wpa_supplicant.conf  (qcwcn Soong module already installs it)
#   - android.hardware.wifi.supplicant-service.rc  (AOSP wpa Soong installs it)
# Both cause kati "overriding commands for target".
#
# init.anakin.wifi.rc: starts oneshot wpa_supplicant when wifi HAL/driver
# are up (AOSP rc is disabled+oneshot; lazy interface start is unreliable).
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/wifi/wlan_mac.bin:$(TARGET_COPY_OUT_VENDOR)/firmware/wlan/qca_cld/wlan/wlan_mac.bin \
    $(LOCAL_PATH)/wifi/wlan_mac.bin:$(TARGET_COPY_OUT_VENDOR)/firmware/wlan/qca_cld/wlan_mac.bin \
    $(LOCAL_PATH)/init/init.anakin.wifi.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/init.anakin.wifi.rc \
    vendor/asus/anakin/proprietary/vendor/etc/wifi/wpa_supplicant_overlay.conf:$(TARGET_COPY_OUT_VENDOR)/etc/wifi/wpa_supplicant_overlay.conf \
    vendor/asus/anakin/proprietary/vendor/etc/wifi/p2p_supplicant_overlay.conf:$(TARGET_COPY_OUT_VENDOR)/etc/wifi/p2p_supplicant_overlay.conf \
    vendor/asus/anakin/proprietary/vendor/etc/wifi/vendor_cmd.xml:$(TARGET_COPY_OUT_VENDOR)/etc/wifi/vendor_cmd.xml \
    vendor/asus/anakin/proprietary/vendor/etc/wifi/icm.conf:$(TARGET_COPY_OUT_VENDOR)/etc/wifi/icm.conf \
    vendor/asus/anakin/proprietary/vendor/etc/wifi/fstman.ini:$(TARGET_COPY_OUT_VENDOR)/etc/wifi/fstman.ini

PRODUCT_PACKAGES += \
    cnss-daemon \
    wpa_supplicant \
    hostapd

# RIL / modem bring-up
#
# Symptoms: "SIM card is missing", qcrilNrd seccomp abort, modem OFFLINING.
# ELFs must be Soong prebuilts (A16 forbids ELF in PRODUCT_COPY_FILES).
# Modules live at end of vendor/asus/anakin/Android.bp (Soong only loads
# files named Android.bp — a side *.bp is ignored). Non-ELF configs stay here.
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

# ASUS factory scripts: set multisim from /vendor/factory/SIMCODE and
# default_network from /vendor/factory/COUNTRY. Stock init.qcom.rc starts
# vendor.simcode / vendor.country but the scripts were never packaged.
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

# Biometrics — stock Goodix HIDL 2.1 HAL (from phone dump WW-33.0210.0210.200)
#
# Service binary is the stock prebuilt (prefer:true). Init .rc comes from the
# AOSP module of the same name (hardware/interfaces/.../2.1-service.rc) —
# do NOT PRODUCT_COPY the stock .rc or kati fails with overriding commands.
# VINTF: android.hardware.biometrics.fingerprint@2.1 is in hidl/manifest.xml.
# Node perms: init.goodixfp.rc device-added + init.anakin.modules.rc after gf_spi.
PRODUCT_COPY_FILES += \
    frameworks/native/data/etc/android.hardware.fingerprint.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.fingerprint.xml \
    $(LOCAL_PATH)/init/android.hardware.biometrics.fingerprint@2.1-service.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/android.hardware.biometrics.fingerprint@2.1-service.rc

# Stock Goodix binary (prefer:true in vendor Android.bp). AOSP module of the
# same name is suppressed, so its init_rc never lands — copy ours above or
# vendor.fps_hal never starts → setup shows no fingerprint.
PRODUCT_PACKAGES += \
    android.hardware.biometrics.fingerprint@2.1-service

# Device init from stock dump
#
# First-stage mount runs *before* /vendor exists. ABL sets
# androidboot.fstab_suffix=default and init looks for fstab.default under
# /first_stage_ramdisk/ (and a few fallbacks). Stock vendor_boot ships it at
# first_stage_ramdisk/fstab.{default,emmc}. The vendor/etc copy alone is too
# late — PRODUCT_PACKAGES fstab.*.vendor_ramdisk never had an Android.bp, so
# nothing landed in the ramdisk.
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/init/fstab.default:$(TARGET_COPY_OUT_VENDOR)/etc/fstab.emmc \
    $(LOCAL_PATH)/init/fstab.default:$(TARGET_COPY_OUT_VENDOR_RAMDISK)/first_stage_ramdisk/fstab.default \
    $(LOCAL_PATH)/init/fstab.default:$(TARGET_COPY_OUT_VENDOR_RAMDISK)/first_stage_ramdisk/fstab.emmc \
    $(LOCAL_PATH)/init/init.cnss-daemon.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/init.cnss-daemon.rc \
    $(LOCAL_PATH)/init/init.goodixfp.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/init.goodixfp.rc \
    $(LOCAL_PATH)/init/init.airtrigger.disable.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/init.airtrigger.disable.rc \
    $(LOCAL_PATH)/init/init.qti-hal-bringup.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/init.qti-hal-bringup.rc \
    $(LOCAL_PATH)/init/init.anakin.modules.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/init.anakin.modules.rc \
    $(LOCAL_PATH)/init/los-klog.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/los-klog.rc

# capabilityconfigstore + perf userspace configs (missing on prior vendor images).
PRODUCT_COPY_FILES += \
    $(ANAKIN_ADSP_PROP)/etc/configstore/vpp.configstore.xml:$(TARGET_COPY_OUT_VENDOR)/etc/configstore/vpp.configstore.xml \
    $(ANAKIN_ADSP_PROP)/etc/configstore/wigig.xml:$(TARGET_COPY_OUT_VENDOR)/etc/configstore/wigig.xml \
    $(ANAKIN_ADSP_PROP)/etc/perf/commonresourceconfigs.xml:$(TARGET_COPY_OUT_VENDOR)/etc/perf/commonresourceconfigs.xml \
    $(ANAKIN_ADSP_PROP)/etc/perf/perfboostsconfig.xml:$(TARGET_COPY_OUT_VENDOR)/etc/perf/perfboostsconfig.xml \
    $(ANAKIN_ADSP_PROP)/etc/perf/perfconfigstore.xml:$(TARGET_COPY_OUT_VENDOR)/etc/perf/perfconfigstore.xml \
    $(ANAKIN_ADSP_PROP)/etc/perf/targetconfig.xml:$(TARGET_COPY_OUT_VENDOR)/etc/perf/targetconfig.xml \
    $(ANAKIN_ADSP_PROP)/etc/perf/targetresourceconfigs.xml:$(TARGET_COPY_OUT_VENDOR)/etc/perf/targetresourceconfigs.xml

# perf/iop HAL backends (dlopen'd by vendor.qti.hardware.perf / iop services).
PRODUCT_PACKAGES += \
    libqti-perfd \
    libqti-iopd \
    libperfioctl \
    libthermalclient

# TEE / keystore bring-up: qseecomd.rc starts /vendor/bin/qseecomd but extract
# never shipped the ELF (or libdrmfs). Soong only loads files named Android.bp —
# modules live at end of vendor/asus/anakin/Android.bp (not a separate *.bp).
PRODUCT_PACKAGES += \
    qseecomd \
    libdrmfs

# --- Soft KeyMint / gatekeeper (bring-up crutch) ---
# Hardware path is blocked: vendor.qseecomd exits 255 (RPMB_INIT), QTI
# keymaster@4.1 never binds, keystore2 aborts, vold waits forever.
# Software KeyMint + soft gatekeeper let keystore2 complete maintenance so
# we can boot past logo and get adb. NOT for production / Play Integrity.
# Re-enable QTI keymaster/gatekeeper once RPMB/persist/qseecomd is fixed.
# QTI HALs are left packaged but their init .rc files are disabled (see
# vendor/asus/anakin/proprietary/vendor/etc/init/*-qti.rc + keymasterd.rc).
PRODUCT_PACKAGES += \
    android.hardware.security.keymint-service \
    android.hardware.gatekeeper@1.0-service.software

PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/init/init.soft-keymint.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/init.soft-keymint.rc \
    $(LOCAL_PATH)/init/init.boot-breadcrumbs.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/init.boot-breadcrumbs.rc

# /batinfo is a separate ext4 partition (init.asus.rc). Mount point is created
# via BOARD_ROOT_EXTRA_FOLDERS; with system-as-root that directory is merged
# into system.img, so sepolicy/vendor must label /batinfo (bat_file).

# UDFPS extension consumed by SurfaceFlinger for the FOD overlay
TARGET_SURFACEFLINGER_UDFPS_LIB := //$(LOCAL_PATH):libudfps_extension.anakin

# Boot control — must be a real HAL. The old HIDL setup was broken:
# android.hardware.boot@1.2-service is passthrough, but no
# android.hardware.boot@1.0-impl-*.so was installed, so the service dies and
# BootControlClient::WaitForService() spins forever (logo hang after second
# stage). Stock 1.1 blobs are also unusable: modern clients reject HIDL ≤1.1.
# Use QTI AIDL instead (hardware/qcom-caf/bootctrl/aidl).
PRODUCT_PACKAGES += \
    android.hardware.boot-service.qti \
    android.hardware.boot-service.qti.recovery

# Camera
PRODUCT_COPY_FILES += \
    frameworks/native/data/etc/android.hardware.camera.flash-autofocus.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.camera.flash-autofocus.xml \
    frameworks/native/data/etc/android.hardware.camera.front.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.camera.front.xml \
    frameworks/native/data/etc/android.hardware.camera.full.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.camera.full.xml \
    frameworks/native/data/etc/android.hardware.camera.raw.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.camera.raw.xml

# Display — full QTI CAF product (mapper@3/4-impl-qti-display, allocator,
# composer, gralloc4, SF props). Missing mapper caused Adreno eglSubDriver to
# fail and META-EGL fell back to software ("no suitable EGLConfig").
$(call inherit-product, hardware/qcom-caf/sm8350/display/config/display-product.mk)

# vndservicemanager is only auto-pulled for SHIPPING_API_LEVEL ≤ 29
# (base_vendor.mk). We ship 30, but QTI HWC still does
# ProcessState(/dev/vndbinder) + QService("display.qservice") → hangs forever
# without vndservicemanager, so IComposer never registers.
PRODUCT_PACKAGES += \
    vndservicemanager \
    vndservice

PRODUCT_COPY_FILES += \
    frameworks/native/data/etc/android.hardware.touchscreen.multitouch.jazzhand.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.touchscreen.multitouch.jazzhand.xml

# Do NOT package AOSP android.hardware.graphics.composer@2.4-service
# (fbdev fallback). QTI vendor.qti.hardware.display.composer-service is the
# real HWC (from display-product.mk).
PRODUCT_PACKAGES += \
    vendor.lineage.livedisplay@2.0-service-sdm \
    vendor.lineage.livedisplay@2.0-service.anakin

# Fastcharge
PRODUCT_PACKAGES += \
    vendor.lineage.fastcharge@1.0-service.anakin

# Health
PRODUCT_PACKAGES += \
    android.hardware.health-service.qti \
    android.hardware.health-service.qti_recovery

# Init
PRODUCT_PACKAGES += \
    fstab.default \
    init.asus.rc \
    init.asus.recovery.rc \
    init.asus.usb.rc \
    init.anakin.rc \
    init.target.rc

# Vendor ueventd — stock qcom rules (kgsl 0666 system system, ion, etc.).
# Without this, /dev/kgsl-3d0 stays 0600 root:root → Adreno EGL fails to open
# device → META-EGL software fallback → "no suitable EGLConfig found".
# Path must be /vendor/etc/ueventd.rc (not /vendor/ueventd.rc) on A12+.
# (Previous PRODUCT_PACKAGES ueventd.asus.rc / ueventd.qcom.rc were phantom modules.)
# 2026-07-15: switched source to device-tree copy of the stock file plus a
# /dev/goodix_fp 0660 system system rule (fingerprint HAL runs as system and
# could not open the root:root 0600 node; the rc chowns race gf_spi modprobe).
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/init/ueventd.anakin.rc:$(TARGET_COPY_OUT_VENDOR)/etc/ueventd.rc

# Lights
PRODUCT_PACKAGES += \
    android.hardware.lights-service.qti

# Lineage Health — floods logcat (missing battery sysfs nodes on this kernel).
# Re-enable once charging sysfs paths are mapped for anakin.
# PRODUCT_PACKAGES += \
#     vendor.lineage.health-service.default

# Media
PRODUCT_COPY_FILES += \
    frameworks/av/media/libstagefright/data/media_codecs_google_audio.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs_google_audio.xml \
    frameworks/av/media/libstagefright/data/media_codecs_google_c2.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs_google_c2.xml \
    frameworks/av/media/libstagefright/data/media_codecs_google_c2_audio.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs_google_c2_audio.xml \
    frameworks/av/media/libstagefright/data/media_codecs_google_c2_video.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs_google_c2_video.xml \
    frameworks/av/media/libstagefright/data/media_codecs_google_telephony.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs_google_telephony.xml \
    frameworks/av/media/libstagefright/data/media_codecs_google_video.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs_google_video.xml

# NFC
# TODO(nfc): NXP vendor makefile not available for 23.2 — restubbed. $(call inherit-product, vendor/nxp/nfc/nfc-vendor-product.mk)
# TODO(nfc): $(call inherit-product, vendor/nxp/secure_element/se-vendor-product.mk)

PRODUCT_COPY_FILES += \
    frameworks/native/data/etc/android.hardware.nfc.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.nfc.xml \
    frameworks/native/data/etc/android.hardware.nfc.hce.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.nfc.hce.xml

# Partitions
PRODUCT_USE_DYNAMIC_PARTITIONS := true

# Power
PRODUCT_PACKAGES += \
    android.hardware.power-service-qti

# Sensors
PRODUCT_COPY_FILES += \

PRODUCT_PACKAGES += \
    android.hardware.sensors-service.multihal \
    sensors.anakin

# Shipping API
PRODUCT_SHIPPING_API_LEVEL := 30

# IAmTheDarkOne ROM kernel (5.4.241-IAmTheDarkOne-qgki / monothlic NH) uses a
# custom LOCALVERSION. check_vintf can't resolve a kernel FCM level for that
# string ("No runtime info from device"). Skip the --kernel requirement
# enforcement; full manifest/compat-matrix VINTF checks still run.
PRODUCT_OTA_ENFORCE_VINTF_KERNEL_REQUIREMENTS := false

# --- Root / debug (IAmTheDarkOne bring-up + Magisk / NetHunter)
# Always lunch lineage_anakin-userdebug (or eng). These props keep adbd rootable
# and make the image clearly a debug/root-capable build.
# Magisk app + busybox come from vendor/magisk/magisk.mk (lineage_anakin.mk).
PRODUCT_PROPERTY_OVERRIDES += \
    ro.secure=0 \
    ro.adb.secure=0 \
    ro.debuggable=1 \
    persist.sys.usb.config=adb \
    sys.usb.config=adb \
    persist.vendor.usb.config=adb \
    ro.logd.kernel=true \
    persist.logd.size=4M \
    persist.log.tag=I \
    service.adb.root=1 \
    ro.hardware.fingerprint=goodixfp \
    persist.sys.fp.navigation=1

PRODUCT_DEFAULT_PROPERTY_OVERRIDES += \
    ro.secure=0 \
    ro.adb.secure=0 \
    ro.debuggable=1 \
    persist.sys.usb.config=adb \
    sys.usb.config=adb \
    service.adb.root=1 \
    ro.hardware.fingerprint=goodixfp

# Touch
PRODUCT_PACKAGES += \
    vendor.lineage.touch@1.0-service.anakin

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

# Vibrator
PRODUCT_PACKAGES += \
    android.hardware.vibrator.service.anakin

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
