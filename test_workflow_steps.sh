#!/usr/bin/env bash
#
# test_workflow_steps.sh -- exercises the pieces of the CI workflow that
# rewrite or inspect BoardConfig.mk, so a broken regex is caught here rather
# than 90 minutes into a cloud build.
#
# Runs on Linux, macOS, and Git Bash on Windows.
#
set -uo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# Git Bash on Windows may only expose a Windows Store alias for python3,
# which fails at runtime. Verify the interpreter actually runs.
PY=""
for candidate in python3 python; do
    if command -v "$candidate" >/dev/null 2>&1 && "$candidate" -c "pass" >/dev/null 2>&1; then
        PY="$candidate"
        break
    fi
done
if [ -z "$PY" ]; then
    echo "No working python interpreter found on PATH." >&2
    exit 2
fi

pass=0
fail=0
ok()  { printf '  ok    %s\n' "$1"; pass=$((pass+1)); }
bad() { printf '  FAIL  %s\n' "$1"; fail=$((fail+1)); }

inject() { "$PY" "$HERE/scripts/inject_cmdline.py" "$1" "$2" >/dev/null; }

guard() { grep -qE '^BOARD_KERNEL_CMDLINE[ \t]*:?=[ \t]*[^[:space:]]' "$1"; }

echo
echo "== inject: empty cmdline gets a value =="
cp "$HERE/BoardConfig.mk" "$TMP/a.mk"
inject "console=ttyHSL0,115200n8 androidboot.hardware=htc_a50mgp_dug" "$TMP/a.mk"
if grep -qx 'BOARD_KERNEL_CMDLINE := console=ttyHSL0,115200n8 androidboot.hardware=htc_a50mgp_dug' "$TMP/a.mk"; then
    ok "value written exactly"
else
    bad "value not written; got: $(grep -E '^BOARD_KERNEL_CMDLINE' "$TMP/a.mk")"
fi
if guard "$TMP/a.mk"; then ok "guard sees it as present"; else bad "guard wrongly reports empty"; fi

echo
echo "== inject: existing value is replaced, not appended =="
cp "$HERE/BoardConfig.mk" "$TMP/b.mk"
inject "first=1" "$TMP/b.mk"
inject "second=2" "$TMP/b.mk"
count=$(grep -cE '^BOARD_KERNEL_CMDLINE' "$TMP/b.mk")
if [ "$count" -eq 1 ] && grep -qx 'BOARD_KERNEL_CMDLINE := second=2' "$TMP/b.mk"; then
    ok "single line, latest value wins"
else
    bad "expected 1 line with second=2, got $count line(s): $(grep -E '^BOARD_KERNEL_CMDLINE' "$TMP/b.mk")"
fi

echo
echo "== inject: backslashes survive (re.sub template bug) =="
cp "$HERE/BoardConfig.mk" "$TMP/c.mk"
weird='a=1 b=\d+ c=[x] d=\1 e=\g<0>'
if inject "$weird" "$TMP/c.mk" && grep -qxF "BOARD_KERNEL_CMDLINE := $weird" "$TMP/c.mk"; then
    ok "backslashes preserved literally"
else
    bad "backslashes mangled; got: $(grep -E '^BOARD_KERNEL_CMDLINE' "$TMP/c.mk")"
fi

echo
echo "== inject: other variables are untouched =="
cp "$HERE/BoardConfig.mk" "$TMP/f.mk"
inject "x=1" "$TMP/f.mk"
diffcount=$(diff <(grep -vE '^BOARD_KERNEL_CMDLINE' "$HERE/BoardConfig.mk") \
                 <(grep -vE '^BOARD_KERNEL_CMDLINE' "$TMP/f.mk") | wc -l)
if [ "$diffcount" -eq 0 ]; then ok "no collateral edits"; else bad "$diffcount diff line(s) outside the cmdline"; fi

echo
echo "== inject: missing assignment is appended =="
printf 'DEVICE_PATH := device/htc/htc_a50mgp_dug\n' > "$TMP/g.mk"
inject "added=1" "$TMP/g.mk"
if grep -qx 'BOARD_KERNEL_CMDLINE := added=1' "$TMP/g.mk"; then
    ok "appended when absent"
else
    bad "not appended; file is: $(cat "$TMP/g.mk")"
fi

echo
echo "== guard: empty cmdline is rejected =="
cp "$HERE/BoardConfig.mk" "$TMP/d.mk"
if guard "$TMP/d.mk"; then
    bad "guard accepted an empty cmdline (this is the dangerous case)"
else
    ok "guard rejects empty cmdline"
fi

echo
echo "== guard: whitespace-only cmdline is rejected =="
printf 'BOARD_KERNEL_CMDLINE :=   \n' > "$TMP/e.mk"
if guard "$TMP/e.mk"; then bad "guard accepts whitespace-only"; else ok "guard rejects whitespace-only"; fi

echo
printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
