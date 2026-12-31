#!/usr/bin/env bash
# Package the prepared kernel tree as a portable external-module build environment.
#
# Layout of the archive:
#   kernel/            kernel source tree (no .git)
#   kernel/out/        build outputs needed by kbuild for external modules
#   env.sh             exports the arch/toolchain variables for module builds
#   README.md          quick start
set -euo pipefail
# shellcheck source=common.sh
source "$(dirname "$0")/common.sh"

for required in \
    "$KERNEL_SRC/Makefile" \
    "$KERNEL_OUT/.config" \
    "$KERNEL_OUT/Module.symvers" \
    "$KERNEL_OUT/include/generated/autoconf.h" \
    "$KERNEL_OUT/include/config/auto.conf" \
    "$KERNEL_OUT/scripts/mod/modpost"; do
    if [ ! -e "$required" ]; then
        echo "error: missing $required; run build-kernel.sh first" >&2
        exit 1
    fi
done

stage="$WORK/kernel-env"
rm -rf "$stage"
mkdir -p "$stage/kernel/out"

# Full source tree (kbuild parses Makefiles/Kbuild all over it), minus .git and
# the original output directory.
tar -C "$KERNEL_SRC" --exclude=./.git --exclude=./out -cf - . |
    tar -C "$stage/kernel" -xf -

# Only the prepared files external module builds actually use; skip the huge
# intermediate objects and vmlinux.
for entry in .config .version Module.symvers vmlinux.symvers; do
    if [ -e "$KERNEL_OUT/$entry" ]; then
        cp -a "$KERNEL_OUT/$entry" "$stage/kernel/out/"
    fi
done
for dir in include scripts arch/arm64/include; do
    mkdir -p "$stage/kernel/out/$dir"
    cp -a "$KERNEL_OUT/$dir/." "$stage/kernel/out/$dir/"
done

cat > "$stage/env.sh" <<'EOF'
# Source this file to build external modules against this kernel environment.
_kernel_env_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export KERNEL_SRC="${KERNEL_SRC:-$_kernel_env_dir/kernel}"
export KERNEL_OUT="${KERNEL_OUT:-$KERNEL_SRC/out}"
export ARCH=arm64
export SUBARCH=arm64
export LLVM=1
export LLVM_IAS=1
export CLANG_TRIPLE=aarch64-linux-gnu-
export CROSS_COMPILE=aarch64-linux-gnu-
# Build a module:
#   make -C "$KERNEL_SRC" O="$KERNEL_OUT" M=/path/to/module modules
EOF

cat > "$stage/README.md" <<'EOF'
# nksu-virt kernel module build environment

Prebuilt GKI aarch64 kernel source + `out/` for out-of-tree module builds.

## Requirements

`clang`/`lld` (LLVM 19), GNU make, `bc bison flex libssl-dev libelf-dev`,
`aarch64-linux-gnu-gcc` (cross binutils/gcc only).

## Quick start

```sh
tar --zstd -xf kernel-env.tar.zst
cd kernel-env
source ./env.sh

# Build your module (must match this kernel's vermagic/modversions):
make -C "$KERNEL_SRC" O="$KERNEL_OUT" M=/path/to/module modules
```

`env.sh` sets `ARCH=arm64`, `LLVM=1`, `CROSS_COMPILE=aarch64-linux-gnu-`.
To use `ccache`, export `CC="ccache clang" HOSTCC="ccache clang" HOSTCXX="ccache clang++"`.

## Contents

- `kernel/` – kernel source tree
- `kernel/out/` – `.config`, `Module.symvers`, generated headers, built kbuild host tools
- `env.sh` – environment exports
EOF

archive="$OUT/kernel-env.tar.zst"
tar -C "$stage" --use-compress-program='zstd -T0 -10' -cf "$archive" \
    kernel env.sh README.md

echo "kernel build environment: $archive"
ls -lh "$archive"
