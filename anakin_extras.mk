# Optional extras (KernelSU manager, busybox, debug adb). Not enabled by default.
# ANAKIN_BUILD_KSU=true m bacon

PRODUCT_PROPERTY_OVERRIDES += \
    ro.secure=0 \
    ro.adb.secure=0 \
    service.adb.root=1 \
    ro.logd.kernel=true \
    persist.logd.size=4M

PRODUCT_DEFAULT_PROPERTY_OVERRIDES += \
    ro.secure=0 \
    ro.adb.secure=0 \
    service.adb.root=1

PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/init/los-klog.rc:$(TARGET_COPY_OUT_VENDOR)/etc/init/los-klog.rc
