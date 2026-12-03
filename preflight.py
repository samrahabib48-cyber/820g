#!/usr/bin/env python3
"""
preflight.py -- static checks on the device tree before you spend hours on a build.

Runs on Windows, macOS and Linux. It does not build anything; it catches the
mistakes that only surface 40 minutes into a compile.

    python preflight.py
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.abspath(__file__))
errors = []
warnings = []
notes = []


def read(rel):
    path = os.path.join(ROOT, rel)
    if not os.path.isfile(path):
        errors.append(f"missing file: {rel}")
        return ""
    with open(path, "r", encoding="utf-8", errors="replace") as fh:
        return fh.read()


def mkvar(text, name):
    """Value of a make variable, ignoring trailing comments.

    Uses literal space/tab classes rather than a whitespace class so the match
    cannot run past the end of the line and pick up the next one.
    """
    m = re.search(rf"^{re.escape(name)}[ \t]*:?=[ \t]*(.*)$", text, re.M)
    if not m:
        return None
    value = re.sub(r"[ \t]+#.*$", "", m.group(1)).strip()
    return value


def strip_comments(text):
    """Drop full-line # comments so checks do not fire on documentation."""
    return "\n".join(
        ln for ln in text.splitlines() if not ln.lstrip().startswith("#")
    )


board = read("BoardConfig.mk")
device = read("device.mk")
product = read("twrp_htc_a50mgp_dug.mk")
products = read("AndroidProducts.mk")

# ---------------------------------------------------------------- device path
dev_path = mkvar(board, "DEVICE_PATH")
if dev_path != "device/htc/htc_a50mgp_dug":
    errors.append(f"DEVICE_PATH is {dev_path!r}, expected 'device/htc/htc_a50mgp_dug'")
else:
    notes.append("DEVICE_PATH matches the folder name the tree is installed under")

# ------------------------------------------------------- forbidden leftovers
forbidden = {
    "BOARD_SUPER_PARTITION_SIZE": "dynamic partitions do not exist on Android 4.4",
    "PRODUCT_USE_DYNAMIC_PARTITIONS": "dynamic partitions do not exist on Android 4.4",
    "BOARD_AVB_ENABLE": "AVB does not exist on MT6592",
    "BOARD_AVB_RECOVERY_KEY_PATH": "AVB does not exist on MT6592",
    "TW_INCLUDE_CRYPTO_FBE": "FBE does not exist on Android 4.4",
    "TW_USE_FSCRYPT_POLICY": "fscrypt does not exist on Android 4.4",
    "TW_INCLUDE_FASTBOOTD": "fastbootd needs dynamic partitions",
    "PLATFORM_VERSION": "overriding this breaks a modern source tree",
    "BUILD_BROKEN_DUP_RULES": "Android 10+ only",
    "BOARD_ROOT_EXTRA_FOLDERS": "Android 10+ only",
}
for var, why in forbidden.items():
    if re.search(rf"^\s*{re.escape(var)}\s*:?=", board, re.M):
        errors.append(f"BoardConfig.mk still sets {var} ({why})")

# ------------------------------------------------------------------ cpu / arch
checks = {
    "TARGET_BOARD_PLATFORM": "mt6592",
    "TARGET_CPU_VARIANT": "cortex-a7",
    "TARGET_ARCH": "arm",
    "TARGET_ARCH_VARIANT": "armv7-a-neon",
    "BOARD_KERNEL_PAGESIZE": "2048",
    "BOARD_KERNEL_BASE": "0x10000000",
    "TW_THEME": "portrait_hdpi",
}
for var, want in checks.items():
    got = mkvar(board, var)
    if got != want:
        errors.append(f"{var} is {got!r}, expected {want!r}")

# ---------------------------------------------------------------------- kernel
kpath = os.path.join(ROOT, "prebuilt", "kernel")
if not os.path.isfile(kpath):
    errors.append("prebuilt/kernel is missing")
else:
    size = os.path.getsize(kpath)
    with open(kpath, "rb") as fh:
        head = fh.read(16)
    if head[:4] == b"\x88\x16\x88\x58":
        declared = int.from_bytes(head[4:8], "little")
        payload = declared + 512
        notes.append(
            f"prebuilt/kernel is an MTK-wrapped blob (magic 0x58881688, "
            f"declared payload {declared}, file {size})"
        )
        if payload != size:
            warnings.append(
                f"MTK header declares {payload} bytes but file is {size} bytes"
            )
        if head[8:14] != b"KERNEL":
            warnings.append(f"unexpected MTK part name {head[8:14]!r}")
    elif head[:8] == b"ANDROID!":
        notes.append("prebuilt/kernel is a raw Android boot image, not a zImage")
        errors.append(
            "TARGET_PREBUILT_KERNEL points at a full boot.img. Extract the kernel "
            "from it first (unpack_bootimg) and point at the kernel payload."
        )
    else:
        warnings.append(
            f"prebuilt/kernel has unrecognised magic {head[:4].hex()}; "
            "verify it is a kernel this device can boot"
        )

# --------------------------------------------------------------------- cmdline
cmdline = mkvar(board, "BOARD_KERNEL_CMDLINE")
if cmdline is None or cmdline == "":
    warnings.append(
        "BOARD_KERNEL_CMDLINE is empty. Extract it from the stock boot.img of "
        "this handset before building; a wrong cmdline produces an image that "
        "does not boot."
    )
else:
    notes.append(f"BOARD_KERNEL_CMDLINE set ({len(cmdline)} chars)")

# ----------------------------------------------------------------------- fstab
fstab_rel = "recovery/root/system/etc/recovery.fstab"
fstab = read(fstab_rel)
fstab_target = mkvar(board, "TARGET_RECOVERY_FSTAB")
if fstab_target and fstab_target != f"$(DEVICE_PATH)/{fstab_rel}":
    errors.append(
        f"TARGET_RECOVERY_FSTAB points at {fstab_target!r} but the file lives at "
        f"$(DEVICE_PATH)/{fstab_rel}"
    )

data_lines = [
    ln for ln in fstab.splitlines()
    if ln.strip() and not ln.strip().startswith("#")
]
if not data_lines:
    errors.append(f"{fstab_rel} has no entries")
for ln in data_lines:
    cols = ln.split()
    if len(cols) < 5:
        errors.append(f"{fstab_rel}: not a v2 entry ({len(cols)} columns): {ln.strip()}")
        continue
    if cols[0].startswith("/dev/block/mmcblk0p"):
        warnings.append(
            f"{fstab_rel}: raw node {cols[0]} for {cols[1]}; by-name symlinks are safer"
        )

if "by-name" in fstab:
    notes.append("fstab uses /dev/block/bootdevice/by-name symlinks")

# ----------------------------------------------------------------------- flags
flags = read("recovery/root/system/etc/twrp.flags")
for ln in flags.splitlines():
    s = ln.strip()
    if not s or s.startswith("#"):
        continue
    if s.startswith("/super"):
        errors.append("twrp.flags still lists /super; this device has no super partition")

# --------------------------------------------------------------------- product
if "vendor/twrp/config/common.mk" not in product:
    errors.append("twrp_htc_a50mgp_dug.mk does not inherit vendor/twrp/config/common.mk")
if "device/htc/htc_a50mgp_dug/device.mk" not in product:
    errors.append("twrp_htc_a50mgp_dug.mk does not inherit the device.mk")
if "twrp_htc_a50mgp_dug.mk" not in products:
    errors.append("AndroidProducts.mk does not reference twrp_htc_a50mgp_dug.mk")
if "PRODUCT_USE_DYNAMIC_PARTITIONS" in strip_comments(device):
    errors.append("device.mk still sets PRODUCT_USE_DYNAMIC_PARTITIONS")

# ---------------------------------------------------------------------- report
print()
for n in notes:
    print(f"  ok    {n}")
for w in warnings:
    print(f"  WARN  {w}")
for e in errors:
    print(f"  FAIL  {e}")

print()
if errors:
    print(f"{len(errors)} blocking problem(s), {len(warnings)} warning(s).")
    sys.exit(1)
print(f"No blocking problems. {len(warnings)} warning(s) to review.")
