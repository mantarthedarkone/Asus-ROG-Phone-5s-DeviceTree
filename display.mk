#
# NOT INCLUDED in the build (reference only). The SurfaceFlinger timers were
# moved into device.mk on 2026-12-12; the rest is untested.
#
# Display: 144 Hz peak refresh + auto-brightness (stock panel NT36672E FHD+)
#
# Stock dump (anakin-dump/buildinfo/display_info.txt):
#   modes: 144 / 120 / 60 Hz @ 1080x2448, defaultMode peak 144
#   nits curve 5..450, brightnessDefault ~0.224
#
# Confirmed working on LOS before =m audio/camera/NFC bring-up (mid Jul 2026).
#

# --- SurfaceFlinger / scheduler (stock getprop + peak/min) ---
PRODUCT_DEFAULT_PROPERTY_OVERRIDES += \
    ro.surface_flinger.use_content_detection_for_refresh_rate=true \
    ro.surface_flinger.set_touch_timer_ms=200 \
    ro.surface_flinger.set_idle_timer_ms=80 \
    ro.surface_flinger.set_display_power_timer_ms=1000 \
    ro.surface_flinger.force_hwc_copy_for_virtual_displays=true \
    ro.surface_flinger.max_frame_buffer_acquired_buffers=3 \
    ro.surface_flinger.max_virtual_display_dimension=4096 \
    ro.surface_flinger.has_wide_color_display=true \
    ro.surface_flinger.has_HDR_display=true \
    ro.surface_flinger.wcg_composition_dataspace=143261696 \
    ro.surface_flinger.protected_contents=true \
    ro.surface_flinger.use_color_management=true \
    ro.surface_flinger.supports_background_blur=1 \
    ro.surface_flinger.peak_refresh_rate=144 \
    ro.surface_flinger.min_refresh_rate=60

PRODUCT_VENDOR_PROPERTIES += \
    vendor.display.enable_optimize_refresh=1 \
    vendor.display.comp_mask=0 \
    vendor.display.disable_excl_rect=0 \
    vendor.display.disable_excl_rect_partial_fb=1 \
    vendor.display.use_smooth_motion=1 \
    persist.sys.sf.color_mode=0 \
    persist.sys.sf.native_mode=0

# Also on product/system for Settings / DisplayModeController.
PRODUCT_PRODUCT_PROPERTIES += \
    ro.surface_flinger.peak_refresh_rate=144 \
    ro.surface_flinger.min_refresh_rate=60
