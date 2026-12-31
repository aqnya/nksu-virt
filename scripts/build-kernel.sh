#!/usr/bin/env bash
# Build the GKI virt/aarch64 kernel image.
set -euo pipefail
# shellcheck source=common.sh
source "$(dirname "$0")/common.sh"

clone_at_ref "$KERNEL_REPO" "$KERNEL_BRANCH" "$KERNEL_REF" "$KERNEL_SRC"
echo "kernel: branch=$KERNEL_BRANCH commit=$(git -C "$KERNEL_SRC" rev-parse HEAD)"

cd "$KERNEL_SRC"

export ARCH=arm64 SUBARCH=arm64
export LLVM=1 LLVM_IAS=1
export CLANG_TRIPLE=aarch64-linux-gnu-
export CROSS_COMPILE=aarch64-linux-gnu-

if [ -z "${CC:-}" ] && command -v ccache >/dev/null 2>&1; then
    CC="ccache clang"
    HOSTCC="ccache clang"
    HOSTCXX="ccache clang++"
fi
CC="${CC:-clang}"
HOSTCC="${HOSTCC:-clang}"
HOSTCXX="${HOSTCXX:-clang++}"

make_args=(
    O=out
    ARCH=arm64
    LLVM=1
    LLVM_IAS=1
    CLANG_TRIPLE=aarch64-linux-gnu-
    CROSS_COMPILE=aarch64-linux-gnu-
    "CC=$CC"
    "HOSTCC=$HOSTCC"
    "HOSTCXX=$HOSTCXX"
)

make "${make_args[@]}" gki_defconfig
scripts/kconfig/merge_config.sh -O out -m out/.config "$ROOT/config/virt.fragment"
scripts/config --file out/.config \
    --set-str LOCALVERSION "$LOCALVERSION" \
    --disable DEBUG_INFO_DWARF5 \
    --disable DEBUG_INFO_BTF \
    --disable KASAN \
    --disable KASAN_HW_TAGS \
    --disable UBSAN \
    --disable CFI_CLANG \
    --disable SHADOW_CALL_STACK \
    --disable AUTOFDO_CLANG \
    --disable RUST \
    --disable MODULE_SIG \
    --disable WERROR \
    --enable DEBUG_INFO_NONE \
    --enable LTO_NONE
make "${make_args[@]}" olddefconfig
make "${make_args[@]}" headers_install >/dev/null

check_config() {
    local key="$1" value="$2"
    if ! grep -qx "$key=$value" out/.config; then
        echo "error: $key=$value is not set in out/.config" >&2
        grep -E "^${key}=" out/.config >&2 || true
        exit 1
    fi
}

check_config CONFIG_BPF_SYSCALL y
check_config CONFIG_KPROBES y
check_config CONFIG_SECURITY_SELINUX y
check_config CONFIG_KALLSYMS_ALL y
check_config CONFIG_MODULES y
check_config CONFIG_MODVERSIONS y
check_config CONFIG_VIRTIO_BLK y
check_config CONFIG_VIRTIO_PCI y
check_config CONFIG_VIRTIO_MMIO y
check_config CONFIG_SERIAL_AMBA_PL011_CONSOLE y
check_config CONFIG_LOCALVERSION "\"$LOCALVERSION\""
if grep -qx 'CONFIG_MODULE_SIG=y' out/.config; then
    echo "error: CONFIG_MODULE_SIG is still enabled; unsigned nksu.ko would not load portably" >&2
    exit 1
fi

make "${make_args[@]}" -j"$JOBS" Image Image.gz
make "${make_args[@]}" modules_prepare

if [ ! -s out/vmlinux.symvers ]; then
    echo "error: out/vmlinux.symvers is missing after the kernel build" >&2
    exit 1
fi
# Building only Image skips the modules target, so modpost leaves the exported
# vmlinux symbols in vmlinux.symvers instead of Module.symvers. External module
# builds read Module.symvers; for nksu (which only needs vmlinux exports) the
# vmlinux-only list is sufficient and avoids compiling every GKI module.
if [ ! -s out/Module.symvers ]; then
    cp out/vmlinux.symvers out/Module.symvers
fi

cp out/arch/arm64/boot/Image "$OUT/Image"
cp out/arch/arm64/boot/Image.gz "$OUT/Image.gz"
cp out/.config "$OUT/kernel.config"
cp out/System.map "$OUT/System.map"
write_source_info

echo "Kernel artifacts:"
ls -lh "$OUT/Image" "$OUT/Image.gz" "$OUT/kernel.config" "$OUT/System.map"
