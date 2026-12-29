#!/usr/bin/env bash
# Build out-of-tree nksu.ko against the prepared virt kernel tree.
set -euo pipefail
# shellcheck source=common.sh
source "$(dirname "$0")/common.sh"

clone_at_ref "$NKSU_REPO" "" "$NKSU_REF" "$NKSU_DIR"
echo "nksu: ref=$NKSU_REF commit=$(git -C "$NKSU_DIR" rev-parse HEAD)"

if [ ! -f "$KERNEL_OUT/Module.symvers" ]; then
    echo "error: $KERNEL_OUT/Module.symvers is missing; build the kernel first" >&2
    exit 1
fi

if [ -z "${CC:-}" ] && command -v ccache >/dev/null 2>&1; then
    CC="ccache clang"
    HOSTCC="ccache clang"
    HOSTCXX="ccache clang++"
fi
CC="${CC:-clang}"
HOSTCC="${HOSTCC:-clang}"
HOSTCXX="${HOSTCXX:-clang++}"

export ARCH=arm64
export LLVM=1 LLVM_IAS=1
export CROSS_COMPILE=aarch64-linux-gnu-

make -C "$KERNEL_SRC" \
    O="$KERNEL_OUT" \
    M="$NKSU_DIR/kernel" \
    IDIR="$NKSU_DIR/kernel/include" \
    ARCH=arm64 \
    LLVM=1 \
    LLVM_IAS=1 \
    CROSS_COMPILE=aarch64-linux-gnu- \
    "CC=$CC" \
    "HOSTCC=$HOSTCC" \
    "HOSTCXX=$HOSTCXX" \
    CONFIG_NKSU=m \
    "CONFIG_NKSU_DEBUG=$NKSU_DEBUG" \
    KBUILD_MODPOST_WARN=1 \
    modules

ko="$NKSU_DIR/kernel/nksu.ko"
if [ ! -f "$ko" ]; then
    ko="$(find "$NKSU_DIR" "$KERNEL_OUT" -name nksu.ko -type f -print -quit)"
fi
if [ -z "$ko" ] || [ ! -f "$ko" ]; then
    echo "error: nksu.ko was not produced" >&2
    exit 1
fi

if command -v llvm-strip >/dev/null 2>&1; then
    llvm-strip -d "$ko"
fi

cp "$ko" "$OUT/nksu.ko"
write_source_info

echo "nksu artifact:"
ls -lh "$OUT/nksu.ko"
if command -v modinfo >/dev/null 2>&1; then
    modinfo "$OUT/nksu.ko" | grep -E '^(filename|license|description|vermagic|name):' || true
fi
