# 验证与回退

[English](TESTING.md) · [接入说明](README.zh.md)

## 离线检查

在仓库根目录运行，需要 Bash、`nix-command`、flakes、jq、zstd、nixfmt、ShellCheck、actionlint、alsaucm，并缓存[固定的 nixpkgs](nixpkgs.nix)。此检查不会编译 Linux 或激活系统。

```sh
bash ci/check.sh
```

检查覆盖模块导出、默认值、内核配置请求、主机覆盖和[可选服务](tests/features.nix)。功能测试使用替代内核。[可选包测试](tests/optional.sh)用虚拟声卡解析 UCM 端点，用合成数据检查 SLPI 安装路径和原始、压缩 Venus 镜像的摘要处理，不访问真实音频流或固件。测试根设备是占位符，不可部署。

已有[内核源码](kernel.nix)缓存和实际固件包时，可用 `{ full = true; firmware = [ … ]; }` 代替测试参数 `{}`，进一步求值内核、initrd、系统派生和引导器的 DTB 路径。首次取源可能需要较大下载量。完整求值不等于构建。

## 内核构建和 Cachix

向原仓库的 `7.4` 推送时，[工作流](.github/workflows/kernel.yml)按**最后一条提交的标题**选择作业。前缀不区分大小写。

- `docs` 和 `chore` 跳过所有作业，无论是否带作用域或 `!`（如 `docs:`、`chore!:`、`docs(kernel)!:`）。GitHub 仍可能显示一条已跳过的运行记录。
- 其他任意类型的提交只要作用域恰为 `no-build`，就只运行 `check`（如 `feat(no-build):`、`fix(no-build)!:`、`ci(no-build):`）。在描述或正文中提到该标记不生效。
- 其他标题执行 `check`、[原生 ARM64](https://docs.github.com/en/actions/reference/runners/github-hosted-runners) 构建及产物审计。审计和发布检查通过后，自动发布到 Cachix。

若同批推送中较早的提交需要构建，请分开推送，或将触发完整流程的提交放在最后。目标为 `7.4` 的 PR 始终只运行 `check`。手动运行不看提交标题，默认只构建验证，不发布。

`check` 无需缓存令牌。[发布测试](tests/release.sh)使用小型样例和模拟上传。注意磁盘空间和[作业时限](https://docs.github.com/en/actions/reference/limits)。完整 Flake 检查即使使用 `--no-build` 也可能拉取内核源码。

在 `aarch64-linux` 上从干净检出复现构建，不发布：

```bash
nix flake check --no-build --no-write-lock-file
nix build -L --no-link --print-out-paths '.#kernel^out,modules' .#kernel-source
GITHUB_STEP_SUMMARY=/dev/stdout bash ci/release.sh check
```

[发布前检查](ci/release.sh)核对 Image、板级 DTB、驱动文件、许可、最终配置和运行时闭包。`CONFIG_EXTRA_FIRMWARE` 或 `CONFIG_INITRAMFS_SOURCE` 非空会阻止发布。自动检查不能证明授权，也不能发现所有内嵌二进制。请审查源码变动中的固件及[再分发要求](THIRD_PARTY.zh.md)。禁止上传设备固件、initrd、开发输出或系统闭包。

确认最终配置启用了 Rust 和 Rust Binder。审计要求触摸、SPI、Wi-Fi、蓝牙 UART、SM8150 音频、FastRPC、Iris 和 CAMSS 模块均存在且各只有一份。模块存在不等于硬件可用。

### 维护者操作

1. 将共享的 `cachix` 环境限定为仅允许 `main` 和 `7.4` 两个分支，使用精确分支名。两个分支都能访问同一个环境密钥 `CACHIX_AUTH_TOKEN`，请保护这两个分支并审核工作流变更。令牌应仅能写入 `xiaomi-nabu`。
2. 关注账户总占用，包括其他缓存和保留的源码 pin。`NABU_MAX_MIB` 默认限制单次发布的未压缩 NAR 总量不超过 700 MiB，**并非实时剩余容量检查**。
3. 流程核对公钥和 `7.4`，先上传、固定并验证源码，再发布内核和模块，并检查 pin 目标、签名和远端内容。更新不是原子操作。部分失败时先检查三个 pin。要重试当前 `7.4`，选中 `7.4` 分支手动运行 **Nabu kernel** 并勾选 `publish`；不勾选则只构建和验证，不发布。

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

[固定项](https://docs.cachix.org/pins) `nabu-7.4-aarch64-linux-kernel` 与 `nabu-7.4-aarch64-linux-modules` 各保护最新一版 7.4，不更新 7.3.11 的固定项。旧二进制解除保护后仍可能可以下载。任一二进制仍在分发时，不要删除对应源码 pin，并保留备份。[垃圾回收](https://docs.cachix.org/garbage-collection)在账户达到存储上限时跨缓存执行，不由 pin 更新触发。工作流不会自动删除 pin。

## 真机验收

保留已验证的 7.3.11 启动项及独立恢复途径。确保旧系统闭包不会被垃圾回收，并保护启动分区上的内核、DTB 和 initrd。首次启动前检查持久化定时器：异常的未来时间可能提前触发清理。联网校时前核对 RTC、系统时间和 SDAM 访问错误。出现异常时停止测试，从引导菜单启动旧系统，确认 `uname -r` 为 `7.3.11-krjy`，并恢复原来的主机输入。不要盲写 RTC 或 SDAM。

| 范围 | 方法 |
| --- | --- |
| 启动前 | 核对最终配置、`7.4.0-krjy` 模块目录、Image、DTB 和 initrd。确认引导器传递该 DTB。检查 UFS、QMP PHY、根文件系统、GPU 固件和解锁驱动。缺件时不要启动。 |
| 首次启动 | 核对运行中的设备树、根盘挂载和存储错误。分别测试背光、显示模式、触摸四角、手势、旋转和笔。确认 GPU 没有回退到软件渲染。 |
| 高通服务和无线 | 检查协处理器状态、服务日志和重启次数。冷启动后测试 Wi-Fi 传输，连续热重启五次并逐次重连。有恢复途径时才对比关机变通方案，一次卡死即停止。不使用变通方案也能重复通过时再移除。单独测试蓝牙配对和共存。 |
| 音频 | 先验证 UCM 选择、功放保护和校准。不要并行运行另一套混音脚本或提高增益。经许可后从静音开始，短时低音量试播，再单测录音和唤醒。出现爆音、失真或发热立即静音停止。 |
| 电源与时间 | 比较插拔电源前后的读数、电量趋势和温度，不只看图标。过热即停止。检查联网校时前的时间、待机耗电、电源键、开盖唤醒和多次唤醒后的 Wi-Fi。 |
| 视频 | 先做 [Iris 无设备预检](VIDEO.zh.md)。未经单独确认，不要打开任何编解码节点。 |
| 其他外设 | 分别测试 USB 主机和供电角色、键盘、传感器和摄像头。仅有设备节点不能证明功能可用。 |

记录软件版本、硬件变体、测试条件、预期行为和实测结果。区分求值、构建、启动与运行时测试。省略本机部署编号、私人路径、设备标识和网络信息。

## 麦克风和 SLPI

### 音频支持与测试条件

小米平板 5（`xiaomi,nabu`）已验证重启后可使用内置扬声器播放和麦克风双声道录音。测试使用[板级 UCM 配置 `7eb57aa`](https://github.com/Mooling0602/nixos-hardware-xiaomi-nabu/commit/7eb57aa98beb52be928726626e468ac7265bab59)、内核 `7.3.11-krjy`、PipeWire 1.6.12 和 WirePlumber 0.5.21。这些是已验证的版本，不是最低版本要求。该测试由主机单独接通扬声器，不能证明默认配置在全新安装后也能发声。这不是 7.4 的验证结果。

### 主机集成检查

验证默认配置时，只导入板级模块并提供所需固件。不要指定 UCM 包、预设混音控件或启用额外的扬声器服务。使用没有已保存路由的测试账户，冷启动后检查以下项目。先确认音频 DSP 已启动、四个功放均已识别且保护和校准可用，否则不要试播。

用 `wpctl status` 确认声卡、硬件输出和麦克风输入。若启用了 PulseAudio 兼容服务，可用 `pactl list cards` 查看声卡配置。区分当前启用的配置与支持的配置列表。已保存的选择可能覆盖自动选择。

| 检查项 | 预期结果 |
| --- | --- |
| 双向音频 | 没有冲突的策略或已保存配置时，重启后自动选中 `HiFi`，同时出现扬声器输出和麦克风输入。输出的监听源（monitor）不能算作麦克风。 |
| 播放 | 确认功放保护和校准后，从静音开始，用低音量短暂试播轻柔的声音。确认声音可闻且无失真，不能只看 PCM 是否运行。 |
| 录音 | 将扬声器静音，选择麦克风输入，以 48 kHz 双声道录音。比较同一次录音中的安静段和近处发声段，两个声道都应有响应。这不能证明物理麦克风的位置或独立性。 |
| 播放回退 | 选择 `HiFi-Playback`，麦克风输入应消失，硬件输出仍可用。若录音探测失败，确认该配置仍可选，输出不应只剩 `auto_null`。 |
| 释放路由 | 停止音频客户端，在停止 WirePlumber 前从 `HiFi` 切换到 `off` 或 `HiFi-Playback`。对照空闲基线检查录音控件和 PCM 状态。仅静音、挂起节点或停止服务可能无法释放路由。 |

### 故障排查与待验证项

- **缺少双向配置**：[ACP 在启用 Mic 前探测](https://github.com/PipeWire/pipewire/blob/1.6.12/spa/plugins/alsa/acp/alsa-ucm.c#L2559-L2642)。[板级配置](ucm2/Xiaomi/nabu/HiFi.conf)依次选择 DEC5/6、AIF1 TX5/6，再接通 `SLIMBUS_0_TX`。仅接通后端时，PCM 可能成功打开，但在 `PREPARE` 阶段返回 `EALREADY`（`-114`）。离线检查只能验证映射与顺序，不能验证硬件工作状态。
- **录音音量过低**：检查静音状态、恢复的路由音量和声卡级默认值。未设置 `channelVolumes` 和 `device.routes.default-source-volume` 时，[WirePlumber 0.5.21](https://gitlab.freedesktop.org/pipewire/wireplumber/-/blob/0.5.21/src/scripts/device/apply-routes.lua#L55-65) 可能将该声卡的 `device.routes.default-sink-volume` 用于输入。应在主机上分别配置输入和输出，不要直接提高 ADC 增益。
- **高通滤波器**：录音结束后，TX5/6 截止频率可能保持在 150 Hz。[编解码器驱动](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/sound/soc/codecs/wcd934x.c#L5032-L5084)上电时设置该值，未保存原值。请与测试前的实际值比较，不要写死复位值。
- **TX5 欠载**：[状态 `0x6`](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/sound/soc/codecs/wcd934x.c#L2277-L2310) 同时表示欠载和端口关闭。结合停流时间、帧数和 XRUN 判断是否丢帧。若流中报错或告警重复出现，停止测试。

各扬声器能否独立工作、休眠恢复、空闲功耗和长期稳定性仍需单独验证。

### SLPI

导入器只检查小端 ELF32 文件前缀，不验证镜像完整性、签名和板级兼容性。不要将拆分镜像直接改名。部署前须审查配套的 Hexagon 文件系统、设备专属校准、注册数据访问和 FastRPC/SSC 服务。不要复制其他设备的校准数据。单独获准测试启动后，先确认 SLPI 运行稳定、无崩溃或无线回归，再验证传感器对物理变化的响应、休眠恢复和待机耗电。异常时回退到原启动项。

## 核对 UPower 充放电状态

[7.4.0 电量计](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/drivers/power/supply/qcom_bms/qcom_fg.c#L1152-L1153)已按充电为正上报。请保留 UPower 的负电流判断，它不会控制充电硬件。

分别用 USB-PD 和普通 USB 充电器，在相近电量和负载下与 7.3.11 对照。记录插入后到稳定充电的时间、电池电流和温度变化，检查息屏、唤醒和接近满电时的表现。3 A 是 PMIC 的快充电流上限，5 秒是 APSD 重试窗口，均不是验收目标。若出现异常发热或反复断充，立即断开充电器，停止测试并回退。

在电池未满时，对照 `/sys/class/power_supply/` 下内置电池的 `status`、`current_now`（µA）、`capacity` 与 `upower -d` 中的对应设备。在接电前、接电且电流稳定后、拔线后分别取样，观察数分钟的电量趋势。接电时供电功率仍可能低于平板功耗。只有确认电池确实在充电、电流持续为负且 UPower 一直误报放电时，才重新评估变通方案。
