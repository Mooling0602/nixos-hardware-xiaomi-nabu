# 小米平板 5（nabu）的 NixOS 硬件模块

[English](README.md) · [验证指南](TESTING.zh.md)

**基于 Linux 7.4.0 的实验性配置，仅适用于小米平板 5**（`xiaomi,nabu`、`qcom,sm8150`），不适用于 Pro。此模块用于现有 NixOS 主机，不是镜像或安装器。请保留独立的恢复途径和可启动的备用系统。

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
a630_sqe.fw     a640_gmu.bin     a640_zap.mbn     novatek_nt36523_fw.bin     adsp.mbn
```

启用协处理器服务时还需 `cdsp.mbn`、`modem.mbn` 和 `wlanmdsp.mbn`。配方还可安装 `modemuw.jsn`、`venus.mbn` 和 `cs35l41-dsp1-spk-prot.wmfw`，但不提供扬声器校准数据。请保留通用 WCN3990 固件。[构建时检查](modules/firmware.nix)会在合并后的固件树中查找必需文件（原始或 `.zst`），缺失或为空时报错。它不验证兼容性或再分发许可。

## 不改锁文件试用 7.4

保留 `main` 的 7.3.11 作为回退版本。此分支固定到上游 7.4.0-1 发布说明指定的[提交](https://github.com/Kumar-Jy/linux/tree/429a668ef3e9f93d0f482ddc62ffb33f5b238635)，包含[充电驱动调整](https://github.com/Kumar-Jy/linux/commit/294599cb6e2170f5c3e54cfe50bc6d93c2f2c78a)：PMIC 快充电流上限设为 3 A，充电器自动识别（APSD）的重试窗口缩短至 5 秒。这些是配置值，不代表实测电流或协商耗时。启动和充电表现仍需真机验证。

如果主机的 `nabu` 输入已经锁定在可用的 7.3.11，分支发布后可在主机 Flake 根目录临时覆盖该输入。将 `HOST` 替换为配置名，其他输入、固件和音频配置保持不变：

```sh
nix eval --raw --no-write-lock-file --override-input nabu github:Mooling0602/nixos-hardware-xiaomi-nabu/7.4 \
  .#nixosConfigurations.HOST.config.boot.kernelPackages.kernel.modDirVersion
```

预期为 `7.4.0-krjy`。这只求值，不构建或安装。实际测试时，用已审核的**本仓库提交哈希**替换 URL 末尾的 `7.4`，避免分支移动。若主机另行固定了内核包，请确认它也来自同一输入。去掉覆盖后，应再次得到 `7.3.11-krjy`。切换已运行的内核必须重启；请先保留并保护旧启动项，参见[真机验收](TESTING.zh.md#真机验收)。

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

请自行配置根文件系统及引导器。使用 systemd-boot 时检查 `boot.loader.systemd-boot.installDeviceTree`。模块不选择网络管理器、蓝牙策略、桌面或电源键行为。

## 内置音频

正常导入模块即可启用 PipeWire、WirePlumber、ALSA 和 PulseAudio 兼容层，并加载[板级 UCM 配置](ucm.nix)。无需另设音频选项或编写混音脚本。请将 `adsp.mbn` 与其他固件一并提供。构建时会检查该文件是否存在，但不能验证功放保护或校准。

`HiFi` 提供扬声器播放和双声道录音。录音探测失败时，仍可使用 `HiFi-Playback` 播放。两种配置均在探测前接通扬声器通路，退出时断开。它们设置音量渐变时间，不修改功放增益。初始软件音量只作用于内置声卡，已保存的音量优先。

- **已有系统**：如果主机已自行管理扬声器路由，保留 `hardware.xiaomi-nabu` 下原有的 `audio.ucmPackage = pkgs.callPackage ./xiaomi-nabu/ucm.nix { };`。要迁移到默认方案，请同时移除这项覆盖和旧扬声器脚本，并删除绕过 UCM 的规则。不要让两套配置同时控制同一通路。
- **退出默认方案**：设置 `hardware.xiaomi-nabu.audio.ucmPackage = null;`，将音频栈交给主机管理。显式启用独立 PulseAudio 服务、禁用 PipeWire 音频或禁用 WirePlumber 时，也不会加载板级配置。

7.3.11 的音频验证不能代替 7.4 的[播放和录音回归测试](TESTING.zh.md#主机集成检查)。

## 板级选项

下列选项均位于 `hardware.xiaomi-nabu` 下。

| 选项 | 默认值 | 用途 |
| --- | --- | --- |
| `earlyTouch.enable` | `false` | 将 SPI、Novatek 触控驱动和固件加入 initrd，不附带解锁界面。 |
| `remoteproc.enable` | `false` | 运行 `tqftpserv`，在高通共享内存设备可用时启动 `rmtfs`。不要重复启用已有服务。 |
| `wifiShutdown.enable` | `false` | 热重启卡死时，可尝试在关机阶段卸载 `ath10k_snoc`。驱动须为模块，正在使用时可能无法卸载。 |
| `audio.ucmPackage` | [板级 UCM](ucm.nix) | 替换音频配置包，或设为 `null` 退出默认音频方案。 |
| `iris.firmwareSha256` | `null` | 仅核验合并后的 Venus 镜像，不放行启动。见 [Iris 预检与风险](VIDEO.zh.md)。 |
| `iris.allowFirmwareBoot` | `false` | 仅限已审核的实验，要求固件摘要。探测任一节点就可能使系统挂死。 |
| `iris.cachedCapture` | `false` | 单独试验 CAPTURE MMAP 缓存，要求已放行固件启动。 |

### 实验性 SLPI 软件包

- **传感器**：[slpi-firmware.nix](slpi-firmware.nix) 通过 `pkgs.callPackage ./xiaomi-nabu/slpi-firmware.nix { image = ./private/slpi_nb.mbn; }` 打包单个私有、未压缩的 nabu 镜像。示例仅生成软件包。**暂不要加入 `hardware.firmware`**：即使未设置 `remoteproc.enable`，内核也可能自动启动 SLPI。此包不包含传感器注册数据和用户空间服务。

SLPI 尚未验证。详见[验证步骤](TESTING.zh.md#slpi)和[来源说明](THIRD_PARTY.zh.md#麦克风和-slpi)。

部署前请阅读[验证与回退](TESTING.zh.md)。独立的 `6.17` 分支仅用于对照，不是本分支的依赖。

## 许可证

除另有说明外，本仓库原创的 Nix 模块、打包逻辑、脚本和文档采用 [CC0-1.0](LICENSE)。第三方代码、内核和固件仍适用各自的许可。发布二进制文件前请阅读[第三方声明与再分发限制](THIRD_PARTY.zh.md)。
