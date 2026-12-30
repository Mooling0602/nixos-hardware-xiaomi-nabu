# Xiaomi Pad 5 (nabu) · 基于 Linux 6.17 的 NixOS 硬件支持

[English](README.md)

仅适用于 **小米平板 5**（`xiaomi,nabu`、`qcom,sm8150`），不适用于 Pro。这是供现有 NixOS 主机导入的硬件模块，不是安装器或可启动镜像。固定的 6.17 配置用于对照，不代表建议部署旧内核。

## 选择一个入口

将本目录放到主机配置旁并命名为 `xiaomi-nabu/`。如要复现对照包选择：

```nix
{
  imports = [ ./xiaomi-nabu/baseline.nix ];
  # hardware.xiaomi-nabu.remoteproc.enable = true;
  # hardware.xiaomi-nabu.wifiShutdown.enable = true;
}
```

| 本地导入 | Flake 输出 | 谁提供内核和固件？ |
| --- | --- | --- |
| [default.nix](default.nix) | `nixosModules.xiaomi-pad-5` | 你提供匹配的 `boot.kernelPackages` 和 `hardware.firmware`。通用内核可能缺少设备树或驱动。 |
| [baseline.nix](baseline.nix) | `nixosModules.xiaomi-pad-5-baseline` | [固定包配置](provider.nix)选择 6.17 内核和固件，不导入整机。此入口禁用通用 initrd 驱动集合及 TPM 支持，需要 TPM 解锁时请勿使用。 |

两个入口均默认使用 `aarch64-linux`、`qcom/sm8150-xiaomi-nabu.dtb`、`hardware.graphics.enable = true` 和 `hardware.wirelessRegulatoryDatabase = true`。它们在 initrd 中加入早期 UFS 加载、面板和背光驱动以及三份 Adreno 固件路径。触摸屏在系统阶段需要 `nt36523_ts` 和 `novatek/novatek_nt36523_fw.bin`。

请自行配置根文件系统与引导器，传递匹配的 DTB，并保留恢复途径。使用 systemd-boot 时检查 `boot.loader.systemd-boot.installDeviceTree`。两个入口都不指定网络管理器、桌面或音频路由，也不写入功放增益。

## 可选硬件服务

两个[选项](services.nix)均默认 `false`。仅在硬件匹配的主机上按需分别启用。

- `hardware.xiaomi-nabu.remoteproc.enable`：高通协处理器报告缺少文件或固件服务时可试用。启动 `tqftpserv`，若启动时存在 `/dev/qcom_rmtfs_mem1` 则启动 `rmtfs`。需要 QRTR、内核 PD 映射及匹配的固件。检查单元日志和协处理器状态；主机已提供这些服务时应关闭本选项复测。
- `hardware.xiaomi-nabu.wifiShutdown.enable`：仅适用于 `ath10k_snoc` 为可加载模块且热重启卡死的情况。若该模块已加载，关机目标会请求卸载 `ath10k_snoc` 和 `ath10k_core`。不使用切换配置时可能执行的 `ExecStop`。模块繁忙时卸载可能失败。分别在开启和关闭时多次热重启对照，驱动不再卡死后保持关闭。

## 复核

在本目录执行。需要 `nix-command`、flakes、nixfmt 和已缓存的三份源码。最后一项还需要 Bash、jq、kmod 和已有的内核、模块、合并固件输出。缺缓存不算通过。

```sh
nixfmt --check *.nix tests/*.nix
for f in *.nix tests/*.nix; do nix-instantiate --parse "$f" >/dev/null || exit 1; done
nix flake check --offline --no-build --no-write-lock-file "path:$PWD"
nix eval --offline --option allow-import-from-derivation false --json --file tests/eval.nix
bash tests/check-cache.sh
```

- **已通过：** 格式、语法、flake 导出和[离线求值](tests/eval.nix)，覆盖默认值、主机覆盖、可选单元、initrd 与系统派生。测试根设备是占位符，**不可部署**。
- **缓存中存在：** [脚本](tests/check-cache.sh)核对了 Image、DTB，部分存储、显示、触摸、无线、音频和协处理器驱动，以及 GPU、触摸、DSP、视频和 Wi-Fi 固件。只证明工件存在。
- **未测：** 新构建、initrd 内容、开关机、显示、触摸、GPU 加速、Wi-Fi、蓝牙、音频、协处理器、充电、休眠或摄像头。

## 仅构建内核与使用 Cachix

在原生 `aarch64-linux` 环境的仓库根目录用 Bash 运行下例，例如安装了 Nix 并启用 `nix-command` 的 [GitHub Actions 运行器](https://docs.github.com/en/actions/reference/runners/github-hosted-runners) `ubuntu-24.04-arm`。先检查可用空间，构建可能超出磁盘容量或[时限](https://docs.github.com/en/actions/reference/limits)。此命令不构建 initrd，也不上传任何内容。

```bash
set -euo pipefail
outputs=$(nix build --no-link --print-out-paths -f provider.nix boot.kernelPackages.kernel.out boot.kernelPackages.kernel.modules)
mapfile -t paths <<< "$outputs"
[[ ${#paths[@]} == 2 ]]
closure=$(nix-store -qR "${paths[@]}" | sort -u)
printf '%s\n' "$closure"
[[ "$closure" == "$(sort -u <<< "$outputs")" ]]
```

这里只选择[基线提供方](provider.nix)的内核和模块，不选择其固件包。已有的 6.17 运行时闭包仅含这两个路径，此结论来自缓存，并非重新构建。

出现额外依赖时检查会失败。还须检查最终内核配置（`CONFIG_EXTRA_FIRMWARE`）和输出内容，排除内嵌固件，并遵守[源码与许可要求](THIRD_PARTY.zh.md)。固件和 initrd 留在本地组装。缓存命中要求主机请求相同的存储路径，须对齐 nixpkgs、补丁、配置和覆盖层，仅版本号相同并不足够。

仅在批准发布后，才可对上面核验过的路径使用 `printf '%s\n' "$outputs" | cachix push "$CACHE_NAME"`。[Cachix 还会推送依赖](https://docs.cachix.org/pushing)。避免监听整个存储或[自动推送](https://docs.cachix.org/continuous-integration-setup/github-actions)；仅向受保护、可信的发布步骤提供限定缓存的写入令牌，不向拉取请求提供。缓存地址和可信公钥由使用缓存的主机配置，不写入本模块。

## 核对 UPower 充放电状态

[6.17 电量计](https://gitlab.com/sm8150-mainline/linux/-/blob/v6.17.0-sm8150/drivers/power/supply/qcom_fg.c#L717-740)已将充电电流转换为正值，不采用[旧版变通补丁](https://github.com/scorpiofifth/xiaomi-nabu-flake/blob/fbb79cb54e3511cf525942523ae6431351d03d61/overlays/upower/no-negative-current-check.patch)。该补丁只修改状态判断，不控制充电。

在电池未满时，对照 `/sys/class/power_supply/` 下内置电池的 `status`、`current_now`（µA）、`capacity` 与 `upower -d` 中的对应设备。在接电前、接电且电流稳定后、拔线后分别取样，观察数分钟的电量趋势。接电时供电功率仍可能低于平板功耗。只有确认电池确实在充电、电流持续为负且 UPower 一直误报放电时，才重新评估变通方案。

## 来源

仅采用 [nabu-system](https://github.com/Mooling0602/nabu-nixos-wm/tree/f1e7199f9faad625d4ffa7af666b149f6154d621/pkgs) 的包覆盖层及其锁定的 nixpkgs `83199d0d373dd3ac2b9a1996b1d0263f76ab7a4c`。内核为 [v6.17.0-sm8150](https://gitlab.com/sm8150-mainline/linux/-/tree/v6.17.0-sm8150) 加快照中的补丁和配置。固件输入包括 `linux-firmware 20260810`、[nabu-firmware](https://gitlab.postmarketos.org/panpanpanpan/nabu-firmware) 版本 `1` 和来自求值主机 nixpkgs `c4761e97a7a1219b83355ea42658cecc5f6d9b40` 的 `wireless-regdb 2026.09.03`。本目录不附带固件或内核补丁，再分发前须核实上游授权。

## 许可证

除另有说明外，本仓库原创的 Nix 模块、打包逻辑、脚本和文档采用 [CC0-1.0](LICENSE)。第三方代码、内核和固件仍适用各自的许可。发布二进制文件前请阅读[第三方声明与再分发限制](THIRD_PARTY.zh.md)。
