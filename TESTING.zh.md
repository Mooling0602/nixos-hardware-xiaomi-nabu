# 验证与回退

[English](TESTING.md) · [接入说明](README.zh.md)

## 离线检查

在仓库根目录运行，需要 Bash、`nix-command`、flakes、jq、zstd、nixfmt、ShellCheck、actionlint，并缓存[固定的 nixpkgs](nixpkgs.nix)。此检查不会编译 Linux 或激活系统。

```sh
bash ci/check.sh
```

检查覆盖模块导出、默认值、内核配置请求、主机覆盖和[可选服务](tests/features.nix)。功能测试使用替代内核及空 UCM 包。测试根设备是占位符，不可部署。

已有[内核源码](kernel.nix)缓存和实际固件包时，可用 `{ full = true; firmware = [ … ]; }` 代替测试参数 `{}`，进一步求值内核、initrd、系统派生和引导器的 DTB 路径。首次取源可能需要较大下载量。完整求值不等于构建。

## 内核构建和 Cachix

[工作流](.github/workflows/kernel.yml)对 `main` 的推送和 PR 进行无缓存令牌检查。[发布测试](tests/release.sh)使用小型样例和模拟上传。只有在原仓库 `main` 手动运行时才会在[原生 ARM64](https://docs.github.com/en/actions/reference/runners/github-hosted-runners) 上编译内核。注意磁盘空间和[作业时限](https://docs.github.com/en/actions/reference/limits)。完整 Flake 检查即使使用 `--no-build` 也可能拉取内核源码。

在 `aarch64-linux` 上从干净检出复现构建，不发布：

```bash
nix flake check --no-build --no-write-lock-file
nix build -L --no-link --print-out-paths '.#kernel^out,modules' .#kernel-source
GITHUB_STEP_SUMMARY=/dev/stdout bash ci/release.sh check
```

[发布前检查](ci/release.sh)核对 Image、板级 DTB、驱动文件、许可、最终配置和运行时闭包。`CONFIG_EXTRA_FIRMWARE` 或 `CONFIG_INITRAMFS_SOURCE` 非空会阻止发布。自动检查不能证明授权，也不能发现所有内嵌二进制。请审查源码变动中的固件及[再分发要求](THIRD_PARTY.zh.md)。禁止上传设备固件、initrd、开发输出或系统闭包。

### 维护者操作

1. 保护 `main` 和 GitHub 的 `cachix` 环境，限制仅 `main` 可部署并要求审核。只把限定写入 `xiaomi-nabu` 的 `CACHIX_AUTH_TOKEN` 设为该环境的 Secret。仅发布时需要令牌。
2. 运行 **Nabu kernel**，先不勾选 `publish`。审核体积、源码和结果。变量 `NABU_MAX_MIB` 默认限制单次发布在 Cachix 压缩前的 NAR 总量不超过 700 MiB，**并非实时剩余容量检查**。每次发布前核对账户总占用，包括其他缓存和保留的源码 pin。
3. 确保 `main` 还是已审核的提交，勾选 `publish` 再次运行，届时会重新构建。自动上传已关闭。流程核对公钥和 `main`，先上传、固定并验证源码，再发布内核和模块，并检查 pin 目标、签名和远端内容。更新不是原子操作；部分失败时检查三个 pin 后重试同一版本。

### 对应源码和保留策略

[源码输出](ci/source.nix)包含原始 Linux 树和 nixpkgs（含构建、安装脚本）两份 `.tar.zst` 归档，以及修订号、最终 `.config`、有序补丁、项目配方、COPYING 和 LICENSES。两个二进制输出各自携带上游许可。源码 pin 以内核输出的存储哈希命名。在已信任[项目缓存](README.zh.md)的主机上检出对应已发布版本，或直接用已知的内核存储路径替代第一行，即可获取：

```bash
kernel=$(nix eval --raw .#packages.aarch64-linux.kernel.outPath)
name=${kernel##*/}
source=$(cachix pins get xiaomi-nabu "nabu-source-${name%%-*}" --json |
  jq -er '.lastRevision | select(.orphaned == false) | .storePath')
nix copy --from https://xiaomi-nabu.cachix.org "$source"
printf '%s\n' "$source"
```

[固定项](https://docs.cachix.org/pins) `nabu-aarch64-linux-kernel` 与 `nabu-aarch64-linux-modules` 各保护最新一版。旧二进制解除保护后仍可能可以下载。任一二进制仍在分发时，不要删除对应源码 pin，并保留备份。[垃圾回收](https://docs.cachix.org/garbage-collection)在同一账户的多个缓存间进行，不按子域名隔离。工作流不会自动删除 pin。

## 真机验收

本分支尚未通过下表中的真机验收。请保留可启动的对照系统和独立恢复途径。每次只改变一项。失败时停止测试，撤销该项改动并复测对照组。

| 范围 | 方法 |
| --- | --- |
| 启动前 | 核对最终配置、`7.3.11-krjy` 模块目录、Image、DTB 和 initrd。确认引导器传递该 DTB。检查 UFS、QMP PHY、根文件系统、GPU 固件和解锁驱动。缺件时不要启动。 |
| 首次启动 | 核对运行中的设备树、根盘挂载和存储错误。分别测试背光、显示模式、触摸四角、手势、旋转和笔。确认 GPU 没有回退到软件渲染。 |
| 高通服务和无线 | 检查协处理器状态、服务日志和重启次数。冷启动后测试 Wi-Fi 传输，连续热重启五次并逐次重连。有恢复途径时才对比关机变通方案，一次卡死即停止。不使用变通方案也能重复通过时再移除。单独测试蓝牙配对和共存。 |
| 音频 | 先验证 UCM 选择、功放保护和校准。不要并行运行另一套混音脚本或提高增益。经许可后从静音开始，短时低音量试播，再单测录音和唤醒。出现爆音、失真或发热立即静音停止。 |
| 电源与时间 | 比较插拔电源前后的读数、电量趋势和温度，不只看图标。过热即停止。检查联网校时前的时间、待机耗电、电源键、开盖唤醒和多次唤醒后的 Wi-Fi。 |
| 其他外设 | 分别测试 USB 主机和供电角色、键盘、传感器、摄像头及硬件编解码。仅有设备节点不能证明功能可用。 |

记录固定版本、硬件变体、测试次数、故障表现和回退结果。分别记录求值、构建、启动及各项功能，移除私人路径、设备标识和网络信息。

## 核对 UPower 充放电状态

[7.3.11 电量计](https://github.com/Kumar-Jy/linux/blob/578ad5fa057514e2f464c365b524a9489f522624/drivers/power/supply/qcom_bms/qcom_fg.c#L1152-L1153)已按充电为正上报。请保留 UPower 的负电流判断，它不会控制充电硬件。

在电池未满时，对照 `/sys/class/power_supply/` 下内置电池的 `status`、`current_now`（µA）、`capacity` 与 `upower -d` 中的对应设备。在接电前、接电且电流稳定后、拔线后分别取样，观察数分钟的电量趋势。接电时供电功率仍可能低于平板功耗。只有确认电池确实在充电、电流持续为负且 UPower 一直误报放电时，才重新评估变通方案。
