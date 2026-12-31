# 小米平板 5（nabu）的 NixOS 硬件模块

[English](README.md) · [验证指南](TESTING.zh.md)

**基于 Linux 7.3.11 的实验性配置，仅适用于小米平板 5**（`xiaomi,nabu`、`qcom,sm8150`），不适用于 Pro。此模块用于现有 NixOS 主机，不是镜像或安装器。离线配置检查已通过，但尚未构建或启动新内核。请保留独立的恢复途径和已知可用的 6.17 启动项。

## 接入模块

把本仓库放到主机配置旁，目录名为 `xiaomi-nabu/`。已有匹配的固件包时，导入 [default.nix](default.nix) 并沿用现有包即可。否则，可将合法取得的固件放在单独目录，按下例接入。

```nix
{ pkgs, ... }:
{
  imports = [ ./xiaomi-nabu/default.nix ];
  hardware.firmware = [
    pkgs.linux-firmware
    (pkgs.callPackage ./xiaomi-nabu/firmware.nix { src = ./nabu-blobs; })
  ];
}
```

使用 Flake 时，可以用已固定的输入 `nabu.nixosModules.xiaomi-pad-5` 代替本地导入。模块使用主机的 nixpkgs。固件应通过独立的软件包或求值器可读取的私有输入提供。不要提交固件。进入 Nix store 的文件可能被其他本地用户读取，未经授权请勿上传至公共缓存或发送给远程构建机。

[本地打包配方](firmware.nix)要求原始文件未压缩、直接放在同一目录中。必需文件：

```text
a630_sqe.fw     a640_gmu.bin     a640_zap.mbn     novatek_nt36523_fw.bin
```

启用协处理器服务时还需 `adsp.mbn`、`cdsp.mbn`、`modem.mbn` 和 `wlanmdsp.mbn`。配方还可安装 `modemuw.jsn`、`venus.mbn` 和 `cs35l41-dsp1-spk-prot.wmfw`，但不提供扬声器校准数据。请保留通用 WCN3990 固件。[构建时检查](modules/firmware.nix)会在合并后的固件树中查找必需文件（原始或 `.zst`），缺失或为空时报错。它不验证兼容性或再分发许可。

## 可选预编译内核

模块不会启用缓存。要请求与 CI 一致的内核，在能访问已锁定 Flake 输入 `nabu` 的主机配置中加入以下模块，保留原有固件配置。仅当你信任此签名公钥时才添加缓存设置，且须在**构建前**生效。

```nix
{ pkgs, ... }:
{
  imports = [ nabu.nixosModules.xiaomi-pad-5 ];
  boot.kernelPackages = pkgs.linuxPackagesFor nabu.packages.aarch64-linux.kernel;
  nix.settings = {
    extra-substituters = [ "https://xiaomi-nabu.cachix.org" ];
    extra-trusted-public-keys = [ "xiaomi-nabu.cachix.org-1:66LXnj7giR9gWfY0T6RXw2ijLx9ebTMsPdxvdD9A5cQ=" ];
  };
}
```

公开缓存不代表已有对应构建。重建前先用 `nix build --dry-run` 查看是否需要编译。附加内核补丁、配置或存储路径变化仍可能导致本地编译。参见[CI、缓存保留与对应源码](TESTING.zh.md)。

## 模块默认行为

默认使用 `aarch64-linux`、[板级内核](kernel.nix)和 `qcom/sm8150-xiaomi-nabu.dtb`，启用图形栈及无线监管数据库。initrd 显式请求三份 GPU 固件，默认关闭通用 PC 模块集合。请自行补齐存储或解锁设备所需的驱动。覆盖内核后请重新核对内建的 UFS、显示驱动和设备树。

请自行配置根文件系统及引导器。使用 systemd-boot 时检查 `boot.loader.systemd-boot.installDeviceTree`。模块不选择网络管理器、蓝牙策略、桌面、音频服务器或电源键行为。

## 可选功能

下列选项均位于 `hardware.xiaomi-nabu` 下。建议每次只启用一项。

| 选项 | 默认值 | 用途 |
| --- | --- | --- |
| `earlyTouch.enable` | `false` | 将 SPI、Novatek 触控驱动和固件加入 initrd，不附带解锁界面。 |
| `remoteproc.enable` | `false` | 运行 `tqftpserv`，在高通共享内存设备可用时启动 `rmtfs`。不要重复启用已有服务。 |
| `wifiShutdown.enable` | `false` | 热重启卡死时，可尝试在关机阶段卸载 `ath10k_snoc`。驱动须为模块，正在使用时可能无法卸载。 |
| `audio.ucmPackage` | `null` | 将经审核的 UCM2 配置与标准 ALSA 配置合并，供主机启用的 PipeWire 和 WirePlumber 使用。默认不启用任何路由。 |

### 可选音频与实验性 SLPI 软件包

- **麦克风**：设置 `hardware.xiaomi-nabu.audio.ucmPackage = pkgs.callPackage ./xiaomi-nabu/ucm.nix { };` 可测试[板级配置](ucm.nix)。`HiFi` 同时提供播放和录音，`HiFi-Playback` 仅声明相同的扬声器，不依赖录音探测。该配置不初始化功放。主机须允许 UCM，并只保留一套已验证的播放配置。
- **传感器**：[slpi-firmware.nix](slpi-firmware.nix) 通过 `pkgs.callPackage ./xiaomi-nabu/slpi-firmware.nix { image = ./private/slpi_nb.mbn; }` 打包单个私有、未压缩的 nabu 镜像。示例仅生成软件包。**暂不要加入 `hardware.firmware`**：即使未设置 `remoteproc.enable`，内核也可能自动启动 SLPI。此包不包含传感器注册数据和用户空间服务。

第 41 代系统重启后，用户确认扬声器播放、麦克风录音和 DSH 语音输入均正常。详见[真机验收记录](TESTING.zh.md#麦克风和-slpi)、[主机集成检查](TESTING.zh.md#主机集成检查)和[来源说明](THIRD_PARTY.zh.md#麦克风和-slpi)。SLPI 尚未验证。

部署前请阅读[验证与回退](TESTING.zh.md)。独立的 `6.17` 分支仅用于对照，不是本分支的依赖。

## 许可证

除另有说明外，本仓库原创的 Nix 模块、打包逻辑、脚本和文档采用 [CC0-1.0](LICENSE)。第三方代码、内核和固件仍适用各自的许可。发布二进制文件前请阅读[第三方声明与再分发限制](THIRD_PARTY.zh.md)。
