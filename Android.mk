LOCAL_PATH := $(call my-dir)

ifeq ($(TARGET_DEVICE),htc_a50mgp_dug)
include $(call all-subdir-makefiles,$(LOCAL_PATH))
endif
