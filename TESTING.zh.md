# 验证与回退

[English](TESTING.md) · [接入说明](README.zh.md)

## 离线检查

在仓库根目录运行，需启用 `nix-command` 和 flakes，安装 nixfmt 并缓存[测试主机](tests/eval.nix)固定的 nixpkgs 快照。以下命令不会安装或激活系统。

```sh
nixfmt --check *.nix modules/*.nix tests/*.nix
for f in *.nix modules/*.nix tests/*.nix; do nix-instantiate --parse "$f" >/dev/null || exit 1; done
nix flake check --offline --no-build --no-write-lock-file "path:$PWD"
nix eval --offline --option allow-import-from-derivation false --json --file tests/eval.nix --apply 'test: test {}'
```

检查覆盖模块导出、默认值、内核配置请求、主机覆盖和[可选服务](tests/features.nix)。功能测试使用替代内核及空 UCM 包。测试根设备是占位符，不可部署。

已有[内核源码](kernel.nix)缓存和实际固件包时，可用 `{ full = true; firmware = [ … ]; }` 代替测试参数 `{}`，进一步求值内核、initrd、系统派生和引导器的 DTB 路径。首次取源可能需要较大下载量。完整求值不等于构建。

## 仅构建内核与使用 Cachix

在原生 `aarch64-linux` 环境的仓库根目录用 Bash 运行下例，例如安装了 Nix 并启用 `nix-command` 的 [GitHub Actions 运行器](https://docs.github.com/en/actions/reference/runners/github-hosted-runners) `ubuntu-24.04-arm`。先检查可用空间，构建可能超出磁盘容量或[时限](https://docs.github.com/en/actions/reference/limits)。此命令不构建 initrd，也不上传任何内容。

```bash
set -euo pipefail
outputs=$(nix build --no-link --print-out-paths -f tests/eval.nix --arg kernelOnly true out modules)
mapfile -t paths <<< "$outputs"
[[ ${#paths[@]} == 2 ]]
closure=$(nix-store -qR "${paths[@]}" | sort -u)
printf '%s\n' "$closure"
[[ "$closure" == "$(sort -u <<< "$outputs")" ]]
```

`kernelOnly` 从[测试主机](tests/eval.nix)选择内核和模块，不返回系统报告。仅离线验证了输出选择，尚未验证完整构建及其闭包。

出现额外依赖时检查会失败。还须检查最终内核配置（`CONFIG_EXTRA_FIRMWARE`）和输出内容，排除内嵌固件，并遵守[源码与许可要求](THIRD_PARTY.zh.md)。固件和 initrd 留在本地组装。缓存命中要求主机请求相同的存储路径，须对齐 nixpkgs、补丁、配置和覆盖层，仅版本号相同并不足够。

仅在批准发布后，才可对上面核验过的路径使用 `printf '%s\n' "$outputs" | cachix push "$CACHE_NAME"`。[Cachix 还会推送依赖](https://docs.cachix.org/pushing)。避免监听整个存储或[自动推送](https://docs.cachix.org/continuous-integration-setup/github-actions)；仅向受保护、可信的发布步骤提供限定缓存的写入令牌，不向拉取请求提供。缓存地址和可信公钥由使用缓存的主机配置，不写入本模块。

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
