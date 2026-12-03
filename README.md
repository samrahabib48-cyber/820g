# TWRP device tree — HTC Desire 820G+ dual sim (`a50mgp_dug`)

MediaTek MT6592, Android 4.4, 720×1280.

This tree was rebuilt from the original, which contained settings copied from
other devices. Everything below is what actually applies to this hardware.

---

## 1. What was wrong with the original tree

| Setting | Original | Problem |
|---|---|---|
| `BOARD_SUPER_PARTITION_SIZE` | 9126805504 (8.5 GB) | Dynamic partitions are Android 10+. Device is 16 GB. |
| `BOARD_HTC_DYNAMIC_PARTITIONS_PARTITION_LIST` | `boot misc recovery` | `misc` can never be a dynamic partition. |
| `PRODUCT_USE_DYNAMIC_PARTITIONS` | `true` | Same. |
| `BOARD_AVB_ENABLE` | `true` | AVB does not exist on MT6592. |
| `BOARD_AVB_RECOVERY_KEY_PATH` | `external/avb/test/data/testkey_rsa4096.pem` | A test key, not a device key. |
| `PLATFORM_VERSION` | `4.4.2` | Overriding this breaks a modern source tree; it does not make TWRP 4.4. |
| `TW_INCLUDE_CRYPTO_FBE` | `true` | FBE is Android 7+. This device is full-disk encryption only. |
| `TW_USE_FSCRYPT_POLICY` | `2` | fscrypt does not exist here. |
| `TW_INCLUDE_FASTBOOTD` | `true` | fastbootd requires dynamic partitions. |
| `TW_INPUT_BLACKLIST` | `"hbtp_vm"` | Huawei touchscreen driver. Not present on this device. |
| `TARGET_BOARD_PLATFORM` | `generic` | Should be `mt6592`. |
| `TARGET_CPU_VARIANT` | `generic` | Should be `cortex-a7`. |
| `BUILD_BROKEN_*` | set | Android 10+ only. |
| `recovery.fstab` | v1 format | TWRP 3.x trees require v2. |
| `twrp.flags` | listed `/super` | No super partition on this device. |
| `device.mk` | `fastbootd`, `android.hardware.boot@1.2-impl` | Do not exist on this platform. |
| Folder name | `twrp_device_htc_htc_a50mgp_dug` | Must be installed as `device/htc/htc_a50mgp_dug`. |

`TW_THEME := portrait_hdpi` was **correct** and is unchanged.

---

## 2. The kernel

`prebuilt/kernel` is not a raw `zImage`. It is an MTK-wrapped blob:

```
offset 0x000   magic   0x58881688
offset 0x004   size    0x004DBB20  (5,094,176)
offset 0x008   name    "KERNEL"
file size              5,094,688   = 512-byte header + payload
```

It is packed into the boot image verbatim, header included. Do not strip the
header and do not repack it.

---

## 3. Before you build — the one thing that cannot be guessed

`BOARD_KERNEL_CMDLINE` in `BoardConfig.mk` is **empty**. It must be copied
byte-for-byte from the stock boot image of this exact handset. A wrong or
missing cmdline produces an image that flashes fine and never boots.

```bash
adb shell su -c 'dd if=/dev/block/bootdevice/by-name/boot of=/sdcard/boot.img'
adb pull /sdcard/boot.img
unpack_bootimg --boot_img boot.img      # or: abootimg -i boot.img
```

Paste the `cmdline` value into `BoardConfig.mk`. `build.sh` refuses to run
while it is empty.

While you have the device open, confirm the partition nodes too:

```bash
adb shell ls -l /dev/block/bootdevice/by-name/
adb shell cat /proc/partitions
```

The fstab uses `by-name` symlinks. The original v1 file used raw nodes
(`mmcblk0p2` cache, `p3` userdata, `p4` internal sdcard, `p6` system). If this
unit has no `bootdevice/by-name`, switch the fstab back to those.

---

## 4. Building

Linux only. Not WSL. Not Windows. Not macOS.

**Requirements:** Ubuntu 20.04 or 22.04, 8+ GB RAM, **80 GB free minimum**
(150 GB comfortable), and the standard AOSP build packages:

```bash
sudo apt update
sudo apt install -y git-core gnupg flex bison build-essential zip curl \
    zlib1g-dev gcc-multilib g++-multilib libc6-dev-i386 lib32ncurses5-dev \
    x11proto-core-dev libx11-dev lib32z1-dev libgl1-mesa-dev libxml2-utils \
    xsltproc unzip fontconfig python3 ccache bc rsync
```

`repo`:

```bash
mkdir -p ~/bin && curl https://storage.googleapis.com/git-repo-downloads/repo > ~/bin/repo
chmod a+x ~/bin/repo && export PATH=~/bin:$PATH
```

Then:

```bash
cd /path/to/this/folder
chmod +x build.sh
./build.sh
```

`build.sh` syncs the manifest, installs the tree at
`device/htc/htc_a50mgp_dug`, lunches `twrp_htc_a50mgp_dug-eng`, runs
`mka recoveryimage`, and checks the output against the 10 MB partition limit.

Options:

```bash
./build.sh --no-sync          # reuse an existing source tree
BRANCH=twrp-6.0 ./build.sh    # older branch, if 7.1 does not boot
JOBS=4 ./build.sh             # cap parallelism on a small machine
```

Output: `~/twrp/out/target/product/htc_a50mgp_dug/recovery.img`

---

## 5. Checking the tree without building

`preflight.py` runs anywhere, including Windows, and catches the mistakes that
otherwise only appear 40 minutes into a compile:

```bash
python preflight.py
```

Current status: **0 blocking problems, 1 warning** (the empty cmdline).

---

## 6. Flashing

Test without writing to the device first:

```bash
adb reboot bootloader
fastboot boot recovery.img
```

If it boots and touch works, flash it:

```bash
fastboot flash recovery recovery.img
fastboot reboot recovery
```

---

## 7. If it does not boot

Work through these in order — each one is a distinct failure mode:

1. **Black screen, no backlight.** Wrong `BOARD_KERNEL_CMDLINE` or wrong
   `BOARD_KERNEL_BASE` / `BOARD_KERNEL_PAGESIZE`. Recheck against stock `boot.img`.
2. **Backlight on, nothing drawn.** Wrong `TARGET_RECOVERY_PIXEL_FORMAT`. Try
   `BGRA_8888` instead of `RGBX_8888`.
3. **Draws, but touch does nothing.** Read the real driver name:
   `adb shell cat /proc/bus/input/devices`, then set
   `TW_INPUT_BLACKLIST := "<driver>"` in `BoardConfig.mk`.
4. **Boots, but no partitions mount.** The `by-name` symlinks are wrong for
   this firmware. Go back to the raw `mmcblk0pN` nodes from the v1 fstab.
5. **Image will not flash, "image too large".** Over the 10 MB partition. Set
   `TW_EXTRA_LANGUAGES := false` and `TW_INCLUDE_REPACKTOOLS := false`, or
   confirm the real partition size with `adb shell cat /proc/partitions`.
6. **Build fails in `bootable/recovery`.** Try `BRANCH=twrp-6.0`. TWRP 3.x on a
   kernel 3.4 KitKat device is not a supported combination, and 6.0 is closer
   to the era of this hardware.

---

## 8. Files

```
BoardConfig.mk                            board configuration (rewritten)
device.mk                                 product packages (rewritten)
twrp_htc_a50mgp_dug.mk                    product definition (rewritten)
AndroidProducts.mk                        product registration (rewritten)
Android.mk                                unchanged
vendorsetup.sh                            unchanged
prebuilt/kernel                           MTK-wrapped kernel, unchanged
recovery/root/system/etc/recovery.fstab   v2 format (rewritten)
recovery/root/system/etc/twrp.flags       no /super (rewritten)
build.sh                                  Linux build driver (new)
preflight.py                              static tree checker (new)
```
