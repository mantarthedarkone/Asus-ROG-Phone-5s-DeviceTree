#
# Copyright (C) 2021-2024 The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#

$(call inherit-product, $(SRC_TARGET_DIR)/product/core_64_bit.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/full_base_telephony.mk)
$(call inherit-product, device/asus/anakin/device.mk)
$(call inherit-product, vendor/lineage/config/common_full_phone.mk)

# MindTheGapps (Android 16 = "baklava" branch), synced to vendor/gapps:
#   git clone --depth 1 -b baklava https://gitlab.com/MindTheGapps/vendor_gapps.git vendor/gapps
# Disable: ANAKIN_BUILD_GAPPS=false. Fails loudly if enabled but missing (the old
# inherit-product-if-exists on a non-existent path silently built without GApps).
ANAKIN_BUILD_GAPPS ?= true
ifeq ($(ANAKIN_BUILD_GAPPS),true)
ifeq ($(wildcard vendor/gapps/arm64/arm64-vendor.mk),)
$(error ANAKIN_BUILD_GAPPS=true but vendor/gapps is missing; clone MindTheGapps baklava there or set ANAKIN_BUILD_GAPPS=false)
endif
$(call inherit-product, vendor/gapps/arm64/arm64-vendor.mk)
endif

# Optional KernelSU app + busybox + debug props. Enable: ANAKIN_BUILD_KSU=true
ANAKIN_BUILD_KSU ?= false
ifeq ($(ANAKIN_BUILD_KSU),true)
$(call inherit-product-if-exists, device/asus/anakin/anakin_extras.mk)
$(call inherit-product-if-exists, vendor/kernelsu/kernelsu.mk)
endif

PRODUCT_BRAND := asus
PRODUCT_DEVICE := anakin
PRODUCT_MANUFACTURER := asus
PRODUCT_MODEL := ASUS_I005D
PRODUCT_NAME := lineage_anakin

TARGET_UNOFFICIAL_BUILD_ID := IAmTheDarkOne

PRODUCT_GMS_CLIENTID_BASE := android-asus
PRODUCT_SYSTEM_DEVICE := ASUS_I005D
PRODUCT_SYSTEM_NAME := WW_I005D

PRODUCT_BUILD_PROP_OVERRIDES := \
    DeviceName=$(PRODUCT_SYSTEM_DEVICE) \
    DeviceProduct=$(PRODUCT_SYSTEM_NAME) \
    SystemDevice=$(PRODUCT_SYSTEM_DEVICE) \
    SystemName=$(PRODUCT_SYSTEM_NAME)

# Stock WW firmware used for blobs (A13).
BUILD_FINGERPRINT := asus/WW_I005D/ASUS_I005_1:13/TKQ1.220807.001/33.0210.0210.200-0:user/release-keys
