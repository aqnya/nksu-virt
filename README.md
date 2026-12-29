# nksu-virt

在 GitHub Actions 上构建一套用于 **QEMU virt/aarch64** 的内核测试环境：

- 基于 Android GKI `kernel/common`（默认 `android16-6.12`）的 `gki_defconfig`
- 合并 [`config/virt.fragment`](config/virt.fragment)，内置 virtio/PL011/9p/binder/SELinux/KPROBES 等
- 从 [`nksu-crew/NekoSU`](https://github.com/nksu-crew/NekoSU) 的 `kernel/` 源码树外编译 `nksu.ko`
- 生成最小 initramfs，在 QEMU 中启动并实际 `finit_module()` 加载 `nksu.ko`
- 冒烟测试通过后，自动更新 **prerelease**（默认 tag：`nksu-virt-latest`）

> 这是调试/测试用的滚动 prerelease 镜像，**不要刷到真机**。

## 触发方式

- 推送到 `main`，且改动命中 `.github/workflows/build.yml`、`config.env`、`config/**`、`scripts/**`、`guest/**`
- 或手动 **Actions → Build virt kernel → Run workflow**

手动触发时可以覆盖：

| 输入 | 说明 |
| --- | --- |
| `nksu_ref` | NekoSU 的分支 / tag / commit，留空用 `config.env` 里的 `main` |
| `kernel_branch` | `kernel/common` 分支，留空用 `android16-6.12` |
| `kernel_ref` | 内核 commit（可选），留空跟随分支 tip |
| `debug` | 是否以 `CONFIG_NKSU_DEBUG=y` 编译 `nksu.ko`，默认开 |

## 发布内容

每次成功构建会更新 tag 为 `nksu-virt-latest` 的 prerelease，资产包括：

| 文件 | 用途 |
| --- | --- |
| `Image` / `Image.gz` | 带 virt 配置的 GKI arm64 内核 |
| `nksu.ko` | 对该内核编译出的 NekoSU 模块 |
| `initramfs.cpio.gz` | 自动加载 `nksu.ko` 并检查 `/proc/modules` 的最小 initramfs |
| `kernel.config` | 实际使用的 `.config` |
| `System.map` | 内核符号表 |
| `qemu-smoke.log` | CI 中 QEMU 串口日志（含 `nekosu module loaded successfully` 和 `NKSU_VIRT_SMOKE_PASS`） |
| `source-info.txt` | 内核/NekoSU 的 repo、分支与 commit |
| `SHA256SUMS` | 以上文件的校验和 |

## 在本地跑 QEMU

从 prerelease 下载 `Image`、`initramfs.cpio.gz`（需要 `qemu-system-aarch64`）：

```sh
qemu-system-aarch64 \
  -machine virt -cpu cortex-a72 -m 2048 -smp 2 \
  -kernel Image -initrd initramfs.cpio.gz \
  -nographic -no-reboot -nic none \
  -append "console=ttyAMA0 earlycon=pl011,0x09000000 androidboot.hardware=ranchu androidboot.selinux=permissive loglevel=7 panic=-1"
```

正常输出会包含：

```text
finit_module(/nksu.ko) succeeded
module nksu loaded: yes
NKSU_VIRT_SMOKE_PASS
```

用 `nksu.ko` 调模块时需要注意：内核必须与 `nksu.ko` 来自同一次构建（vermagic/modversions 要匹配）。

## 本地构建

依赖：`git`、`make`、`clang` + `lld`、`aarch64-linux-gnu-gcc`、`bc bison flex libssl-dev libelf-dev cpio gzip`、`qemu-system-aarch64`。

```sh
bash scripts/build-kernel.sh
bash scripts/build-nksu.sh
bash scripts/make-initramfs.sh
bash scripts/run-qemu.sh
```

配置入口在 [`config.env`](config.env)；想改内核 config 就改 [`config/virt.fragment`](config/virt.fragment)。
