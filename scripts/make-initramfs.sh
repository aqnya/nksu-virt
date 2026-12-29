#!/usr/bin/env bash
# Build the tiny QEMU initramfs containing init + nksu.ko.
set -euo pipefail
# shellcheck source=common.sh
source "$(dirname "$0")/common.sh"

CROSS="${CROSS_COMPILE:-aarch64-linux-gnu-}"
if ! command -v "${CROSS}gcc" >/dev/null 2>&1; then
    echo "error: ${CROSS}gcc not found; install gcc-aarch64-linux-gnu or set CROSS_COMPILE" >&2
    exit 1
fi
if ! command -v cpio >/dev/null 2>&1; then
    echo "error: cpio not found" >&2
    exit 1
fi
for required in "$OUT/Image" "$OUT/nksu.ko"; do
    if [ ! -f "$required" ]; then
        echo "error: missing $required; run build-kernel.sh and build-nksu.sh first" >&2
        exit 1
    fi
done

"${CROSS}gcc" -static -Os -s -Wall -Wextra -o "$WORK/init" "$ROOT/guest/init.c"

initramfs_dir="$WORK/initramfs"
rm -rf "$initramfs_dir"
mkdir -p "$initramfs_dir/proc" "$initramfs_dir/sys" "$initramfs_dir/dev" "$initramfs_dir/tmp"
cp "$WORK/init" "$initramfs_dir/init"
cp "$OUT/nksu.ko" "$initramfs_dir/nksu.ko"
chmod 0755 "$initramfs_dir/init"

(
    cd "$initramfs_dir"
    find . -print | cpio -o -H newc --quiet | gzip -9
) > "$OUT/initramfs.cpio.gz"

echo "initramfs: $OUT/initramfs.cpio.gz"
ls -lh "$OUT/initramfs.cpio.gz"
