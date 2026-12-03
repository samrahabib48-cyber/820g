#!/usr/bin/env bash
#
# build.sh -- build TWRP recovery.img for HTC Desire 820G+ dual sim
#             (a50mgp_dug, MediaTek MT6592, Android 4.4)
#
# Run this on Linux (native, VM, or CI). It will not run on Windows.
#
#   ./build.sh                 # sync + build
#   ./build.sh --no-sync       # build only, reuse existing source tree
#   BRANCH=twrp-6.0 ./build.sh # use the older branch
#
set -euo pipefail

DEVICE=${DEVICE:-htc_a50mgp_dug}
VENDOR=${VENDOR:-htc}
BRANCH=${BRANCH:-twrp-7.1}
SRC_ROOT=${SRC_ROOT:-$HOME/twrp}
MANIFEST=${MANIFEST:-https://github.com/minimal-manifest-twrp/platform_manifest_twrp_aosp.git}
JOBS=${JOBS:-$(nproc)}
HERE=$(cd "$(dirname "$0")" && pwd)

say() { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
die() { printf '\n\033[1;31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }

# ------------------------------------------------------------------ preflight
say "Preflight"

[[ "$(uname -s)" == "Linux" ]] || die "This must run on Linux. Windows is not supported."

for tool in git repo python3 make; do
    command -v "$tool" >/dev/null 2>&1 || die "Missing required tool: $tool"
done

# The kernel cmdline is device-specific and cannot be guessed.
CMDLINE=$(sed -n 's/^BOARD_KERNEL_CMDLINE *:= *//p' "$HERE/BoardConfig.mk" | head -1)
if [[ -z "$CMDLINE" && "${ALLOW_EMPTY_CMDLINE:-0}" != "1" ]]; then
    die "BOARD_KERNEL_CMDLINE is empty in BoardConfig.mk.

Extract it from the stock boot image of this exact handset:

    adb shell su -c 'dd if=/dev/block/bootdevice/by-name/boot of=/sdcard/boot.img'
    adb pull /sdcard/boot.img
    unpack_bootimg --boot_img boot.img        # or: abootimg -i boot.img

Copy the cmdline verbatim into BoardConfig.mk. If you are certain this device
boots with an empty cmdline, re-run with ALLOW_EMPTY_CMDLINE=1."
fi

[[ -s "$HERE/prebuilt/kernel" ]] || die "prebuilt/kernel is missing or empty."

FREE_GB=$(df -BG --output=avail "$HOME" | tail -1 | tr -dc '0-9')
[[ "$FREE_GB" -ge 80 ]] || die "Only ${FREE_GB}G free under \$HOME. Need at least 80G."

say "Preflight passed (kernel cmdline: ${CMDLINE:-<empty, forced>})"

# --------------------------------------------------------------------- source
mkdir -p "$SRC_ROOT"
cd "$SRC_ROOT"

if [[ "${1:-}" != "--no-sync" ]]; then
    say "Initialising manifest ($BRANCH)"
    if [[ ! -d .repo ]]; then
        repo init --depth=1 -u "$MANIFEST" -b "$BRANCH"
    fi
    say "Syncing (this takes a while)"
    repo sync -j"$JOBS" --force-sync --no-clone-bundle --no-tags
fi

# ---------------------------------------------------------------------- tree
say "Installing device tree"
DEST="$SRC_ROOT/device/$VENDOR/$DEVICE"
rm -rf "$DEST"
mkdir -p "$(dirname "$DEST")"
cp -a "$HERE" "$DEST"
rm -rf "$DEST/.perch" "$DEST/.git"
echo "  -> $DEST"

# --------------------------------------------------------------- build config
say "Configuring environment"
export LC_ALL=C
export ALLOW_MISSING_DEPENDENCIES=true
export USE_CCACHE=1
export CCACHE_DIR="${CCACHE_DIR:-$HOME/.ccache}"
command -v ccache >/dev/null 2>&1 && ccache -M 20G >/dev/null || true

# shellcheck disable=SC1091
source build/envsetup.sh

say "Lunching twrp_${DEVICE}-eng"
lunch "twrp_${DEVICE}-eng" || die "lunch failed. Check that device/$VENDOR/$DEVICE is present and AndroidProducts.mk is correct."

# ---------------------------------------------------------------------- build
say "Building recoveryimage"
mka recoveryimage -j"$JOBS" || die "Build failed. See the error above."

OUT="$SRC_ROOT/out/target/product/$DEVICE/recovery.img"
[[ -f "$OUT" ]] || die "Build reported success but $OUT does not exist."

SIZE=$(stat -c%s "$OUT")
LIMIT=10485760
say "Built: $OUT"
printf '    size: %s bytes (%.2f MB)\n' "$SIZE" "$(echo "scale=2; $SIZE/1048576" | bc)"
printf '    partition limit: %s bytes (%.2f MB)\n' "$LIMIT" "$(echo "scale=2; $LIMIT/1048576" | bc)"

if [[ "$SIZE" -gt "$LIMIT" ]]; then
    printf '\n\033[1;31mWARNING: image exceeds BOARD_RECOVERYIMAGE_PARTITION_SIZE.\033[0m\n'
    printf 'It will not flash. Free space by setting in BoardConfig.mk:\n'
    printf '    TW_EXTRA_LANGUAGES := false\n'
    printf '    TW_INCLUDE_REPACKTOOLS := false\n'
    printf 'or confirm the real partition size, which may be larger than 10 MB.\n'
fi

say "Done"
cat <<EOF

Flash it:

    adb reboot bootloader
    fastboot flash recovery "$OUT"
    fastboot reboot recovery

Or test without flashing (recommended first):

    fastboot boot "$OUT"

EOF
