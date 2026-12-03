# Building on a free GitHub Actions runner

Your machine cannot build this: no Linux, no toolchain, 39 GB free against a
80 GB minimum, and hardware virtualisation is off in the BIOS. GitHub's runners
solve all four problems for free.

---

## What you get

| | |
|---|---|
| Runner | `ubuntu-latest`, 4 cores, 16 GB RAM, ~14 GB disk before cleanup |
| Disk after cleanup | ~45 GB, which is enough for a TWRP 7.1 sync |
| Wall time | roughly 60–120 minutes per build |
| Cost, public repo | free, unlimited minutes |
| Cost, private repo | free tier is 2,000 min/month, so ~15–30 builds |

A full build is cached nowhere between runs, so every run re-syncs the source.
That is the price of free.

---

## Setup, once

### 1. Create the repository

The device tree must sit at the repository root, not in a subfolder.

```bash
cd /path/to/this/folder
git init
git add .
git commit -m "TWRP device tree for htc_a50mgp_dug"
git branch -M main
git remote add origin https://github.com/<you>/twrp_device_htc_htc_a50mgp_dug.git
git push -u origin main
```

Public is simpler and the minutes are unlimited. Private works too.

### 2. Add the kernel cmdline as a repository variable

This is the step that decides whether the image boots.

**Settings → Secrets and variables → Actions → Variables → New repository variable**

- Name: `BOARD_KERNEL_CMDLINE`
- Value: the cmdline from this handset's stock `boot.img`

Get it with:

```bash
adb shell su -c 'dd if=/dev/block/bootdevice/by-name/boot of=/sdcard/boot.img'
adb pull /sdcard/boot.img
unpack_bootimg --boot_img boot.img      # or: abootimg -i boot.img
```

Copy the `cmdline` field verbatim. It is a variable, not a secret, because it
is not sensitive and you will want to read it back.

If you skip this, the workflow stops at the "Guard against an empty kernel
cmdline" step with an explicit error. It will not silently produce a brick.

### 3. Run it

**Actions → Build TWRP recovery → Run workflow**

Pick the branch (`twrp-7.1` first). Leave `allow_empty_cmdline` off.

---

## Getting the image

When the run finishes, open it and download the artifact
`recovery-htc_a50mgp_dug-twrp-7.1`. It contains `recovery.img` and its SHA-256.

Artifacts expire after 30 days. Download it, do not leave it in the cloud.

Verify before flashing:

```bash
sha256sum -c recovery.img.sha256
```

---

## Flashing

Test without writing to the device:

```bash
adb reboot bootloader
fastboot boot recovery.img
```

If it boots and touch responds, flash it:

```bash
fastboot flash recovery recovery.img
fastboot reboot recovery
```

---

## If the build fails

| Symptom | Cause | Fix |
|---|---|---|
| Fails in "Free disk space" | Runner image grew, cleanup reclaimed less | The step prints available space and fails below 60 GB. Add more `rm -rf` targets. |
| `repo sync` killed, exit 137 | Out of memory | Set `JOBS=2` in the sync step, or use `--depth=1` (already on). |
| `lunch` fails, no product | Device tree not at `device/htc/htc_a50mgp_dug` | Check the "Install device tree" step log lists the nine files. |
| Fails compiling in `bootable/recovery` | TWRP 3.x against a kernel 3.4 KitKat device | Re-run with `twrp_branch: twrp-6.0`. |
| Builds, but "image too large" warning | Over the 10 MB recovery partition | Set `TW_EXTRA_LANGUAGES := false` and `TW_INCLUDE_REPACKTOOLS := false`, or confirm the real partition size. |
| Builds, flashes, black screen | Wrong or empty cmdline | Recheck `BOARD_KERNEL_CMDLINE` against the stock `boot.img`. |

Boot failure modes after a successful build are listed in `README.md` §7.

---

## Local checks, before you push

These run on Windows and catch most workflow mistakes in seconds:

```bash
python preflight.py            # device tree sanity
python validate_workflow.py    # YAML structure + bash -n on every run: block
bash test_workflow_steps.sh    # the cmdline injector and its guard
```

Current status: all three pass. `preflight.py` reports one warning, the empty
cmdline, which is expected until you set the repository variable.

---

## Files added for CI

```
.github/workflows/build-twrp.yml   the workflow
scripts/inject_cmdline.py          writes BOARD_KERNEL_CMDLINE into BoardConfig.mk
validate_workflow.py               local workflow validator
test_workflow_steps.sh             tests for the injector and guard
.gitignore                         keeps build output out of git
```
