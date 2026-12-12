#
# Copyright (C) 2021-2024 The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#

LOCAL_PATH := $(call my-dir)

ifneq ($(filter anakin,$(TARGET_DEVICE)),)

# ASUS keeps fingerprint/sensor calibration under /mnt/vendor/persist and
# exposes it through /vendor/factory. Preserve this symlink or the Goodix
# HAL cannot read fingerprint_cali data and enrollment fails.
FACTORY_MOUNT_POINT_SYMLINK := $(TARGET_OUT_VENDOR)/factory
$(FACTORY_MOUNT_POINT_SYMLINK): $(LOCAL_INSTALLED_MODULE)
	@echo "Creating $@ link"
	@rm -rf $@
	$(hide) ln -sf /mnt/vendor/persist $@

ALL_DEFAULT_INSTALLED_MODULES += $(FACTORY_MOUNT_POINT_SYMLINK)

RFS_MSM_ADSP_SYMLINKS := $(TARGET_OUT_VENDOR)/rfs/msm/adsp
$(RFS_MSM_ADSP_SYMLINKS): $(LOCAL_INSTALLED_MODULE)
	@rm -rf $@/*
	@mkdir -p $@/readonly/vendor
	$(hide) ln -sf /data/vendor/tombstones/rfs/lpass $@/ramdumps
	$(hide) ln -sf /mnt/vendor/persist/rfs/msm/adsp $@/readwrite
	$(hide) ln -sf /mnt/vendor/persist/rfs/shared $@/shared
	$(hide) ln -sf /mnt/vendor/persist/hlos_rfs/shared $@/hlos
	$(hide) ln -sf /vendor/firmware_mnt $@/readonly/firmware
	$(hide) ln -sf /vendor/firmware $@/readonly/vendor/firmware

RFS_MSM_CDSP_SYMLINKS := $(TARGET_OUT_VENDOR)/rfs/msm/cdsp
$(RFS_MSM_CDSP_SYMLINKS): $(LOCAL_INSTALLED_MODULE)
	@rm -rf $@/*
	@mkdir -p $@/readonly/vendor
	$(hide) ln -sf /data/vendor/tombstones/rfs/cdsp $@/ramdumps
	$(hide) ln -sf /mnt/vendor/persist/rfs/msm/cdsp $@/readwrite
	$(hide) ln -sf /mnt/vendor/persist/rfs/shared $@/shared
	$(hide) ln -sf /mnt/vendor/persist/hlos_rfs/shared $@/hlos
	$(hide) ln -sf /vendor/firmware_mnt $@/readonly/firmware
	$(hide) ln -sf /vendor/firmware $@/readonly/vendor/firmware

# Modem rfs links come from hardware/qcom-caf/common (rfs_msm_mpss_*_symlink
# in device.mk). The old directory-target rule here shipped an EMPTY
# /vendor/rfs/msm/mpss: build_image keeps only paths listed in
# ALL_DEFAULT_INSTALLED_MODULES, so links created inside a directory target
# are dropped. adsp/cdsp/slpi below have the same bug (pending, staged).

RFS_MSM_SLPI_SYMLINKS := $(TARGET_OUT_VENDOR)/rfs/msm/slpi
$(RFS_MSM_SLPI_SYMLINKS): $(LOCAL_INSTALLED_MODULE)
	@rm -rf $@/*
	@mkdir -p $@/readonly/vendor
	$(hide) ln -sf /data/vendor/tombstones/rfs/slpi $@/ramdumps
	$(hide) ln -sf /mnt/vendor/persist/rfs/msm/slpi $@/readwrite
	$(hide) ln -sf /mnt/vendor/persist/rfs/shared $@/shared
	$(hide) ln -sf /mnt/vendor/persist/hlos_rfs/shared $@/hlos
	$(hide) ln -sf /vendor/firmware_mnt $@/readonly/firmware
	$(hide) ln -sf /vendor/firmware $@/readonly/vendor/firmware

WIFI_FIRMWARE_SYMLINKS := $(TARGET_OUT_VENDOR)/firmware/wlan/qca_cld
$(WIFI_FIRMWARE_SYMLINKS): $(LOCAL_INSTALLED_MODULE)
	@echo "Creating WiFi firmware symlinks: $@"
	@mkdir -p $@
	# Per-device MAC from the factory persist file, as on stock.
	@mkdir -p $@/wlan
	$(hide) ln -sf /vendor/factory/wlan_mac.bin $@/wlan_mac.bin
	$(hide) ln -sf /vendor/factory/wlan_mac.bin $@/wlan/wlan_mac.bin
	$(hide) ln -sf /vendor/firmware/wlan/qca_cld/wlan/WCNSS_qcom_cfg.ini $@/WCNSS_qcom_cfg.ini

ALL_DEFAULT_INSTALLED_MODULES += \
	$(RFS_MSM_ADSP_SYMLINKS) \
	$(RFS_MSM_CDSP_SYMLINKS) \
	$(RFS_MSM_SLPI_SYMLINKS) \
	$(WIFI_FIRMWARE_SYMLINKS)

endif
