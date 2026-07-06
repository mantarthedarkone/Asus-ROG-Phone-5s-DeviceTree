/*
 * Copyright (C) 2024 The LineageOS Project
 *
 * SPDX-License-Identifier: Apache-2.0
 */

#include <cstdint>

// The Goodix FOD driver on anakin exposes its touch-inside-sensor state
// through a fixed UDFPS status flag. SurfaceFlinger queries this to know
// when to raise display brightness for optical fingerprint capture.
#define COMMAND_NIT 10
#define PARAM_NIT_FOD 1
#define PARAM_NIT_NONE 0

#define TARGET_BRIGHTNESS_OFF 0
#define TARGET_BRIGHTNESS_1000NIT 1

int32_t getUdfpsPressCommand(int32_t brightnessTarget) {
    switch (brightnessTarget) {
        case TARGET_BRIGHTNESS_1000NIT:
            return PARAM_NIT_FOD;
        case TARGET_BRIGHTNESS_OFF:
        default:
            return PARAM_NIT_NONE;
    }
}
