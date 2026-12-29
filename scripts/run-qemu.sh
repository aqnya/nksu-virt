#!/usr/bin/env bash
# Boot the built kernel + initramfs under QEMU virt/aarch64 and verify nksu.ko.
set -euo pipefail
# shellcheck source=common.sh
source "$(dirname "$0")/common.sh"

QEMU="${QEMU:-qemu-system-aarch64}"
if ! command -v "$QEMU" >/dev/null 2>&1; then
    echo "error: $QEMU not found; install qemu-system-arm" >&2
    exit 1
fi
for required in "$OUT/Image" "$OUT/initramfs.cpio.gz"; do
    if [ ! -f "$required" ]; then
        echo "error: missing $required" >&2
        exit 1
    fi
done

LOG="$OUT/qemu-smoke.log"
rm -f "$LOG"

cmd=(
    "$QEMU"
    -machine virt
    -cpu cortex-a72
    -m "$QEMU_MEM"
    -smp "$QEMU_SMP"
    -kernel "$OUT/Image"
    -initrd "$OUT/initramfs.cpio.gz"
    -nographic
    -no-reboot
    -nic none
    -append "console=ttyAMA0 earlycon=pl011,0x09000000 androidboot.hardware=ranchu androidboot.selinux=permissive loglevel=7 panic=-1"
)

set +e
timeout 300 "${cmd[@]}" 2>&1 | tee "$LOG"
status=${PIPESTATUS[0]}
set -e

if [ "$status" -ne 0 ]; then
    echo "error: qemu exited with status $status" >&2
    exit 1
fi

grep -aq 'finit_module(/nksu.ko) succeeded' "$LOG" || {
    echo "error: finit_module did not succeed; see $LOG" >&2
    exit 1
}
grep -aq 'nekosu module loaded successfully' "$LOG" || {
    echo "error: nksu did not report a successful load; see $LOG" >&2
    exit 1
}
grep -aq 'NKSU_VIRT_SMOKE_PASS' "$LOG" || {
    echo "error: guest smoke marker missing; see $LOG" >&2
    exit 1
}

echo "QEMU smoke test passed: nksu.ko loaded on virt/aarch64."
