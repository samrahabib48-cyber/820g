LOCAL_PATH := device/htc/htc_a50mgp_dug

#
# TWRP reads /etc/recovery.fstab and /etc/twrp.flags from the recovery
# ramdisk. Some branches look under /system/etc/ instead, so install both.
#
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/recovery/root/system/etc/recovery.fstab:recovery/root/etc/recovery.fstab \
    $(LOCAL_PATH)/recovery/root/system/etc/recovery.fstab:recovery/root/system/etc/recovery.fstab \
    $(LOCAL_PATH)/recovery/root/system/etc/twrp.flags:recovery/root/etc/twrp.flags \
    $(LOCAL_PATH)/recovery/root/system/etc/twrp.flags:recovery/root/system/etc/twrp.flags

#
# Removed from the original file:
#   PRODUCT_USE_DYNAMIC_PARTITIONS := true
#   fastbootd
#   android.hardware.boot@1.2-impl / .recovery
# None of these exist on an MT6592 KitKat device.
#
