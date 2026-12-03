#
# BoardConfig.mk
# HTC Desire 820G+ dual sim (a50mgp_dug) - MediaTek MT6592 - Android 4.4
#
# Target: TWRP 3.x on platform_manifest_twrp_aosp, branch twrp-7.1
#         (fallback: twrp-6.0 if 7.1 does not boot)
#
# Values marked "VERIFY:" are NOT confirmed against a stock dump of this
# exact device. Confirm them before trusting the resulting recovery.img.
#

DEVICE_PATH := device/htc/htc_a50mgp_dug

# --------------------------------------------------------------- architecture
TARGET_ARCH             := arm
TARGET_ARCH_VARIANT     := armv7-a-neon
TARGET_CPU_ABI          := armeabi-v7a
TARGET_CPU_ABI2         := armeabi
TARGET_CPU_VARIANT      := cortex-a7
TARGET_CPU_SMP          := true
TARGET_BOARD_PLATFORM   := mt6592
TARGET_BOOTLOADER_BOARD_NAME := htc_a50mgp_dug

# Refuse to flash onto a different device.
TARGET_OTA_ASSERT_DEVICE := htc_a50mgp_dug,a50mgp_dug

TARGET_NO_BOOTLOADER := true
TARGET_NO_RADIOIMAGE := true

# --------------------------------------------------------------------- kernel
# prebuilt/kernel is an MTK-wrapped kernel blob, not a raw zImage:
#   0x000  magic 0x58881688
#   0x008  name  "KERNEL"
#   0x004  declared payload size 0x004DBB20 (5,094,176)
#   file size 5,094,688 = 512-byte MTK header + payload
# It is packed into the boot image verbatim, header included. Do not strip.
BOARD_KERNEL_IMAGE_NAME := zImage
TARGET_PREBUILT_KERNEL  := $(DEVICE_PATH)/prebuilt/kernel

BOARD_KERNEL_BASE     := 0x10000000
BOARD_KERNEL_PAGESIZE := 2048
BOARD_KERNEL_OFFSET   := 0x00008000
BOARD_RAMDISK_OFFSET  := 0x01000000
BOARD_TAGS_OFFSET     := 0x00000100
BOARD_SECOND_OFFSET   := 0x00f00000

# VERIFY: this MUST be extracted from the stock boot.img of this device.
#   unpack_bootimg --boot_img boot.img   (or: abootimg -i boot.img)
# Copy the cmdline byte-for-byte. An empty or wrong cmdline will not boot.
# build.sh refuses to build while this is empty unless ALLOW_EMPTY_CMDLINE=1.
BOARD_KERNEL_CMDLINE :=

# ----------------------------------------------------------------- partitions
# VERIFY: carried over from the original tree. Confirm with:
#   adb shell cat /proc/partitions
#   adb shell ls -l /dev/block/bootdevice/by-name/
BOARD_RECOVERYIMAGE_PARTITION_SIZE := 10485760
BOARD_FLASH_BLOCK_SIZE             := 131072

TARGET_USERIMAGES_USE_EXT4 := true

# MT6592 / kernel 3.4 on KitKat has no f2fs support. Do not enable
# TARGET_USERIMAGES_USE_F2FS here.

TARGET_RECOVERY_FSTAB        := $(DEVICE_PATH)/recovery/root/system/etc/recovery.fstab
TARGET_RECOVERY_PIXEL_FORMAT := RGBX_8888

# ----------------------------------------------------------------------- twrp
TW_THEME := portrait_hdpi
TW_SCREEN_BLANK_ON_BOOT := true
TW_USE_TOOLBOX := true

# Adds ~2 MB of fonts. If the image overflows the 10 MB recovery partition,
# turn this off first.
TW_EXTRA_LANGUAGES := true

# KitKat supports full-disk encryption (not FBE/fscrypt). FBE and
# TW_USE_FSCRYPT_POLICY do not exist on this platform and were removed.
TW_INCLUDE_CRYPTO := true

TW_INCLUDE_REPACKTOOLS   := true
TW_INCLUDE_RESETPROP     := true
TW_INCLUDE_LIBRESETPROP  := true
TWRP_INCLUDE_LOGCAT      := true
TARGET_USES_LOGD         := true

# TW_INPUT_BLACKLIST was set to "hbtp_vm", which is a Huawei touchscreen
# driver. It does not exist on this device and was removed. If touch does not
# respond after boot, read the real driver name from
#   adb shell cat /proc/bus/input/devices
# and add it back as: TW_INPUT_BLACKLIST := "<driver>"

# Removed from the original file, all wrong for this hardware:
#   BOARD_SUPER_PARTITION_* / BOARD_HTC_DYNAMIC_PARTITIONS_*  (Android 10+)
#   PRODUCT_USE_DYNAMIC_PARTITIONS                            (Android 10+)
#   BOARD_AVB_* / BOARD_AVB_ENABLE                            (no AVB on MT6592)
#   PLATFORM_VERSION := 4.4.2                                 (breaks modern tree)
#   TW_INCLUDE_CRYPTO_FBE / TW_INCLUDE_FBE_METADATA_DECRYPT   (no FBE)
#   TW_USE_FSCRYPT_POLICY := 2                                (no fscrypt)
#   TW_INCLUDE_FASTBOOTD                                      (no dynamic parts)
#   TW_INCLUDE_NTFS_3G                                        (size vs 10 MB)
#   BOARD_ROOT_EXTRA_FOLDERS += metadata                      (Android 10+)
#   BUILD_BROKEN_*                                            (Android 10+)
