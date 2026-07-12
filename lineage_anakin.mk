#
# Copyright (C) 2021-2023 The LineageOS Project
#
# SPDX-License-Identifier: Apache-2.0
#
# IAmTheDarkOne unofficial LineageOS variant for ASUS ROG Phone 5s (anakin).
# Kernel LOCALVERSION: -IAmTheDarkOne / -IAmTheDarkOne-qgki
# ROM version suffix: UNOFFICIAL-IAmTheDarkOne-anakin
#

# Inherit from those products. Most specific first.
$(call inherit-product, $(SRC_TARGET_DIR)/product/core_64_bit.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/full_base_telephony.mk)

# Inherit from the device configuration.
$(call inherit-product, device/asus/anakin/device.mk)

# Inherit from the Lineage configuration.
$(call inherit-product, vendor/lineage/config/common_full_phone.mk)

PRODUCT_BRAND := asus
PRODUCT_DEVICE := anakin
PRODUCT_MANUFACTURER := asus
PRODUCT_MODEL := ASUS_I005D
PRODUCT_NAME := lineage_anakin

# Lineage UNOFFICIAL id → LINEAGE_VERSION …-UNOFFICIAL-IAmTheDarkOne-anakin
TARGET_UNOFFICIAL_BUILD_ID := IAmTheDarkOne

PRODUCT_GMS_CLIENTID_BASE := android-asus

PRODUCT_SYSTEM_DEVICE := ASUS_I005D
PRODUCT_SYSTEM_NAME := WW_I005D

PRODUCT_BUILD_PROP_OVERRIDES := \
    DeviceName=$(PRODUCT_SYSTEM_DEVICE) \
    DeviceProduct=$(PRODUCT_SYSTEM_NAME) \
    SystemDevice=$(PRODUCT_SYSTEM_DEVICE) \
    SystemName=$(PRODUCT_SYSTEM_NAME)

# Matches the last stock WW firmware for ROG Phone 5/5s (Android 13).
# Update the build number if you extract blobs from a different release.
BUILD_FINGERPRINT := asus/WW_I005D/ASUS_I005_1:13/TKQ1.220807.001/33.0210.0210.200-0:user/release-keys
