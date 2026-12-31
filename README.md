# nksu-virt

Build a kernel test environment for **QEMU virt/aarch64** on GitHub Actions:

- Based on Android GKI `kernel/common` (default `android16-6.12`) with `gki_defconfig`
- Merges [`config/virt.fragment`](config/virt.fragment) to build in virtio/PL011/9p/binder/SELinux/KPROBES, etc.
- Builds `nksu.ko` out-of-tree against the [`nksu-crew/NekoSU`](https://github.com/nksu-crew/NekoSU) `kernel/` source tree
- Packs a minimal initramfs, boots it under QEMU, and actually loads `nksu.ko` via `finit_module()`
- After the smoke test passes, updates a rolling **prerelease** (default tag: `nksu-virt-latest`)

> Rolling debug/test prerelease image only — **do not flash it to a real device**.

## Triggers

- Push to `main` touching `.github/workflows/build.yml`, `config.env`, `config/**`, `scripts/**`, or `guest/**`
- Or manually: **Actions → Build virt kernel → Run workflow**

Manual runs can override:

| Input | Description |
| --- | --- |
| `nksu_ref` | NekoSU branch / tag / commit; empty uses `main` from `config.env` |
| `kernel_branch` | `kernel/common` branch; empty uses `android16-6.12` |
| `kernel_ref` | Kernel commit (optional); empty follows the branch tip |
| `debug` | Build `nksu.ko` with `CONFIG_NKSU_DEBUG=y`; enabled by default |

## Release assets

Each successful build updates the rolling prerelease tagged `nksu-virt-latest` with:

| File | Purpose |
| --- | --- |
| `Image` / `Image.gz` | GKI arm64 kernel with the virt configuration |
| `nksu.ko` | NekoSU module built against that kernel |
| `initramfs.cpio.gz` | Minimal initramfs that auto-loads `nksu.ko` and checks `/proc/modules` |
| `kernel.config` | The actual `.config` used |
| `System.map` | Kernel symbol table |
| `qemu-smoke.log` | QEMU serial log from CI (contains `nekosu module loaded successfully` and `NKSU_VIRT_SMOKE_PASS`) |
| `source-info.txt` | Kernel/NekoSU repo, branch, and commit |
| `release-notes.txt` | Generated release notes, including the local run command |
| `SHA256SUMS` | Checksums for the files above |

If a build fails, the failure log (`build.log`, truncated `qemu-smoke.log` when present) is uploaded to the `nksu-virt-debug` prerelease.

## Running QEMU locally

Download `Image` and `initramfs.cpio.gz` from the prerelease (requires `qemu-system-aarch64`):

```sh
qemu-system-aarch64 \
  -machine virt -cpu cortex-a72 -m 2048 -smp 2 \
  -kernel Image -initrd initramfs.cpio.gz \
  -nographic -no-reboot -nic none \
  -append "console=ttyAMA0 earlycon=pl011,0x09000000 androidboot.hardware=ranchu androidboot.selinux=permissive loglevel=7 panic=-1"
```

Expected output includes:

```text
finit_module(/nksu.ko) succeeded
module nksu loaded: yes
NKSU_VIRT_SMOKE_PASS
```

When using `nksu.ko` to test modules, keep in mind: the kernel and `nksu.ko` must come from the same build (vermagic/modversions must match).

## Building locally

Dependencies: `git`, `make`, `clang` + `lld`, `aarch64-linux-gnu-gcc`, `bc bison flex libssl-dev libelf-dev cpio gzip`, `qemu-system-aarch64`.

```sh
bash scripts/build-kernel.sh
bash scripts/build-nksu.sh
bash scripts/make-initramfs.sh
bash scripts/run-qemu.sh
```

Configuration lives in [`config.env`](config.env); to change the kernel config, edit [`config/virt.fragment`](config/virt.fragment).
