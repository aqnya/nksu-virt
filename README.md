# nksu-virt

Build a QEMU virt/aarch64 GKI kernel with GitHub Actions and publish a prepared
kernel module build environment:

- Based on Android GKI `kernel/common` (default `android16-6.12`) with `gki_defconfig`
- Merges [`config/virt.fragment`](config/virt.fragment) to build in virtio/PL011/9p/binder/SELinux/KPROBES, etc.
- Builds `Image` / `Image.gz` only; no QEMU smoke test in CI
- Packages the kernel source + prepared `out/` into `kernel-env.tar.zst` so you can build out-of-tree modules immediately
- Updates a rolling **prerelease** (default tag: `nksu-virt-latest`)

> Rolling debug/test image only — **do not flash it to a real device**.

## Triggers

- Push to `main` touching `.github/workflows/build.yml`, `config.env`, `config/**`, or `scripts/**`
- Or manually: **Actions → Build virt kernel → Run workflow**

Manual runs can override:

| Input | Description |
| --- | --- |
| `kernel_branch` | `kernel/common` branch; empty uses `android16-6.12` |
| `kernel_ref` | Kernel commit (optional); empty follows the branch tip |

## Release assets

Each successful build updates the rolling prerelease tagged `nksu-virt-latest` with:

| File | Purpose |
| --- | --- |
| `Image` / `Image.gz` | GKI arm64 kernel with the virt configuration |
| `kernel-env.tar.zst` | Kernel source tree + prepared `out/` (config, generated headers, `Module.symvers`, kbuild host tools) + `env.sh` |
| `kernel.config` | The actual `.config` used |
| `System.map` | Kernel symbol table |
| `source-info.txt` | Kernel repo, branch, and commit |
| `release-notes.txt` | Generated release notes, including module build instructions |
| `SHA256SUMS` | Checksums for the files above |

If a build fails, the failure log (`build.log`) is uploaded to the `nksu-virt-debug` prerelease.

## Building kernel modules

Download and extract `kernel-env.tar.zst`, then:

```sh
tar --zstd -xf kernel-env.tar.zst
cd kernel-env
source ./env.sh

make -C "$KERNEL_SRC" O="$KERNEL_OUT" M=/path/to/your/module modules
```

Requirements: `clang`/`lld` (LLVM 19), GNU make, `bc bison flex libssl-dev libelf-dev`,
`aarch64-linux-gnu-gcc`. `env.sh` exports `ARCH=arm64`, `LLVM=1`, and
`CROSS_COMPILE=aarch64-linux-gnu-`.

Your module must match this kernel's vermagic/modversions: build it against the
`Module.symvers` and generated headers shipped in `kernel/out/` (i.e. this exact
archive), not another kernel build.

## Building locally

Dependencies: `git`, `make`, `clang` + `lld`, `aarch64-linux-gnu-gcc`, `bc bison flex libssl-dev libelf-dev zstd`.

```sh
bash scripts/build-kernel.sh
bash scripts/package-kernel-env.sh
```

Configuration lives in [`config.env`](config.env); to change the kernel config, edit [`config/virt.fragment`](config/virt.fragment).
