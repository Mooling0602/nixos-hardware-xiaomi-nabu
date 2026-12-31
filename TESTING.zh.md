# 验证与回退

[English](TESTING.md) · [接入说明](README.zh.md)

## 离线检查

在仓库根目录运行，需要 Bash、`nix-command`、flakes、jq、zstd、nixfmt、ShellCheck、actionlint、alsaucm，并缓存[固定的 nixpkgs](nixpkgs.nix)。此检查不会编译 Linux 或激活系统。

```sh
bash ci/check.sh
```

检查覆盖模块导出、默认值、内核配置请求、主机覆盖和[可选服务](tests/features.nix)。功能测试使用替代内核。[可选包测试](tests/optional.sh)用虚拟声卡解析 UCM 端点，用合成数据检查 SLPI 安装路径，不访问真实音频流或固件。测试根设备是占位符，不可部署。

已有[内核源码](kernel.nix)缓存和实际固件包时，可用 `{ full = true; firmware = [ … ]; }` 代替测试参数 `{}`，进一步求值内核、initrd、系统派生和引导器的 DTB 路径。首次取源可能需要较大下载量。完整求值不等于构建。

## 内核构建和 Cachix

向原仓库的 `main` 推送时，[工作流](.github/workflows/kernel.yml)按**最后一条提交的标题**选择作业。前缀不区分大小写。

- `docs` 和 `chore` 跳过所有作业，无论是否带作用域或 `!`（如 `docs:`、`chore!:`、`docs(kernel)!:`）。GitHub 仍可能显示一条已跳过的运行记录。
- 其他任意类型的提交只要作用域恰为 `no-build`，就只运行 `check`（如 `feat(no-build):`、`fix(no-build)!:`、`ci(no-build):`）。在描述或正文中提到该标记不生效。
- 其他标题依次执行 `check`、[原生 ARM64](https://docs.github.com/en/actions/reference/runners/github-hosted-runners) 构建、产物审计并发布到 `xiaomi-nabu`。

若同批推送中较早的提交需要发布，请分开推送，或将触发完整流程的提交放在最后。目标为 `main` 的 PR 始终只运行 `check`。手动运行不看提交标题，默认只构建验证，不发布。

`check` 无需缓存令牌。[发布测试](tests/release.sh)使用小型样例和模拟上传。注意磁盘空间和[作业时限](https://docs.github.com/en/actions/reference/limits)。完整 Flake 检查即使使用 `--no-build` 也可能拉取内核源码。

在 `aarch64-linux` 上从干净检出复现构建，不发布：

```bash
nix flake check --no-build --no-write-lock-file
nix build -L --no-link --print-out-paths '.#kernel^out,modules' .#kernel-source
GITHUB_STEP_SUMMARY=/dev/stdout bash ci/release.sh check
```

[发布前检查](ci/release.sh)核对 Image、板级 DTB、驱动文件、许可、最终配置和运行时闭包。`CONFIG_EXTRA_FIRMWARE` 或 `CONFIG_INITRAMFS_SOURCE` 非空会阻止发布。自动检查不能证明授权，也不能发现所有内嵌二进制。请审查源码变动中的固件及[再分发要求](THIRD_PARTY.zh.md)。禁止上传设备固件、initrd、开发输出或系统闭包。

### 维护者操作

1. 保护 `main`，在合并或推送前审核变更。限制 GitHub 的 `cachix` 环境仅允许 `main` 部署。只把限定写入 `xiaomi-nabu` 的 `CACHIX_AUTH_TOKEN` 设为该环境的 Secret，仅发布步骤接收令牌。
2. 关注账户总占用，包括其他缓存和保留的源码 pin。`NABU_MAX_MIB` 默认限制单次发布的未压缩 NAR 总量不超过 700 MiB，**并非实时剩余容量检查**。
3. 流程核对公钥和 `main`，先上传、固定并验证源码，再发布内核和模块，并检查 pin 目标、签名和远端内容。更新不是原子操作。部分失败时先检查三个 pin。要重试当前 `main`，手动运行 **Nabu kernel** 并勾选 `publish`；不勾选则只构建和验证，不发布。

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

[固定项](https://docs.cachix.org/pins) `nabu-aarch64-linux-kernel` 与 `nabu-aarch64-linux-modules` 各保护最新一版。旧二进制解除保护后仍可能可以下载。任一二进制仍在分发时，不要删除对应源码 pin，并保留备份。[垃圾回收](https://docs.cachix.org/garbage-collection)在账户达到存储上限时跨缓存执行，不由 pin 更新触发。工作流不会自动删除 pin。

## 真机验收

下表列出完整验收范围。第 41 代音频已通过日常功能验收，测试范围及待验项见表后。请保留可启动的对照系统和独立恢复途径。每次只改变一项。失败时停止测试，撤销该项改动并复测对照组。

| 范围 | 方法 |
| --- | --- |
| 启动前 | 核对最终配置、`7.3.11-krjy` 模块目录、Image、DTB 和 initrd。确认引导器传递该 DTB。检查 UFS、QMP PHY、根文件系统、GPU 固件和解锁驱动。缺件时不要启动。 |
| 首次启动 | 核对运行中的设备树、根盘挂载和存储错误。分别测试背光、显示模式、触摸四角、手势、旋转和笔。确认 GPU 没有回退到软件渲染。 |
| 高通服务和无线 | 检查协处理器状态、服务日志和重启次数。冷启动后测试 Wi-Fi 传输，连续热重启五次并逐次重连。有恢复途径时才对比关机变通方案，一次卡死即停止。不使用变通方案也能重复通过时再移除。单独测试蓝牙配对和共存。 |
| 音频 | 先验证 UCM 选择、功放保护和校准。不要并行运行另一套混音脚本或提高增益。经许可后从静音开始，短时低音量试播，再单测录音和唤醒。出现爆音、失真或发热立即静音停止。 |
| 电源与时间 | 比较插拔电源前后的读数、电量趋势和温度，不只看图标。过热即停止。检查联网校时前的时间、待机耗电、电源键、开盖唤醒和多次唤醒后的 Wi-Fi。 |
| 其他外设 | 分别测试 USB 主机和供电角色、键盘、传感器、摄像头及硬件编解码。仅有设备节点不能证明功能可用。 |

记录固定版本、硬件变体、测试次数、故障表现和回退结果。分别记录求值、构建、启动及各项功能，移除私人路径、设备标识和网络信息。

### 播放回退真机验证（2026-12-31）

**配置枚举和自动选择通过，实际发声尚未验收。** 一台运行第 40 代系统的 nabu 在 `1ec7388` 上仅临时覆盖了播放回退的三份 UCM 配置，未改动录音时序，也未强制指定配置或默认设备。

- PipeWire 1.6.12 列出了 `HiFi-Playback`（优先级 100），双向 `HiFi` 未出现。WirePlumber 0.5.21 自动选中回退配置。在 27 秒观察期内，约 2.08 秒时首次看到真实默认输出，连续 25 次采样均为同一节点。
- `alsa_output.platform-sound.HiFi-Playback__Speaker__sink` 是 `hw:X5,0` 上的双声道 `api.alsa.pcm.sink`，处于挂起状态。全部混音器快照与本轮初始状态一致，未发现新增 Q6AFE、SLIMBUS TX 或功放错误。
- 撤销临时覆盖后恢复为 `off` 和 `auto_null`，未部署。本次仅播放回退测试未运行播放或录音流。

## 麦克风和 SLPI

### 第 41 代：P2 日常使用（2027-01-01）

**一台 nabu 正式部署 [`7eb57aa`](https://github.com/Mooling0602/nixos-hardware-xiaomi-nabu/commit/7eb57aa98beb52be928726626e468ac7265bab59) 后通过日常功能验收。** 重启后桌面自动选中双向 `HiFi`，Noctalia 正常识别音频设备。用户确认内置扬声器播放、麦克风录音和 DSH 语音输入均正常。

- **音量**：主机通过 WirePlumber 为该声卡分别设置扬声器输出 25%、麦克风输入 100%，真机确认生效。这是软件默认音量，不是 UCM 增益设置或扬声器安全上限。
- **使用后**：6 个 PCM 全部关闭。1,467 项控件中，仅 TX5/6 高通截止频率与基线不同（4 Hz → 150 Hz）。再次记录到一次 TX5 欠载（`value 6`），未见 AFE `-114`，用户未感知功能异常。
- **后续跟踪**：保留现有路由，继续观察上述两项驱动行为、休眠恢复、空闲功耗和长期稳定性。日常功能验收不代表已逐一验证四个扬声器或确定物理麦克风位置。

### 第 40 代：双向音频临时测试（2026-12-31 至 2027-01-01）

**一台 nabu 已通过双声道录音和外界声源拾音验证。** 主机在第 40 代系统（`7.3.11-krjy`、PipeWire 1.6.12、WirePlumber 0.5.21）临时覆盖候选配置，测试后撤销。未部署，未验证冷启动。

离线测试检查映射和控件顺序，不执行混音命令。单独使用虚拟 PCM 模拟输入缺失时仍保留播放；ACP 探测与桌面自动选择由真机测试验证。

- **探测**：[ACP 在启用 Mic 前探测](https://github.com/PipeWire/pipewire/blob/1.6.12/spa/plugins/alsa/acp/alsa-ucm.c#L2559-L2642)。未接通后端时，MultiMedia2 打开返回 `EINVAL`；仅接通后端时，10 次 `PREPARE` 均返回 `EALREADY`。依次选择 DEC5/6、AIF1 TX5/6，再接通 `SLIMBUS_0_TX` 后，直接探测与 ACP 均通过准备阶段。不能据此确定唯一根因。模拟通路及 ADC 增益仍由 Mic 管理。
- **桌面**：WirePlumber 自动选中 `HiFi`（优先级 8200），双声道输出为 `hw:X5,0`，双声道输入为 `hw:X5,1`。`HiFi-Playback`（100）仍可选。短音已送入播放 PCM，未确认人耳可闻或四个扬声器均正常。
- **录音**：硬件为 48 kHz、双声道 S24_LE。两次采集均按帧数主动结束，帧数完整。软件输入 15% 时，5 秒共 240,000 帧，客户端样本均低于 −100 dBFS。软件输入系数为 1 时，8 秒共 384,000 帧；扬声器静音且挂起，拍手提示窗（3.5–7 秒）相对起始安静窗（0.5–3 秒）的 FL/FR 均方根电平分别提高 **20.08 / 21.72 dB**。仅比较同一次采集的两个时间窗，不跨次推算增益。两个逻辑声道不能证明物理麦克风的位置、独立性或语音质量。

### 主机集成检查

1. **分开检查输入和输出。** [WirePlumber 0.5.21](https://gitlab.freedesktop.org/pipewire/wireplumber/-/blob/0.5.21/src/scripts/device/apply-routes.lua#L55-65) 优先使用恢复的 `channelVolumes`。若无，输入依次使用设备的 `device.routes.default-source-volume`、设备的 `device.routes.default-sink-volume`、全局输入默认值（通常为 `1.0`）。因此设备的扬声器限音量设置可能影响输入。临时测试的 15%（`0.003375`，−49.43 dB）不是 ADC 测量值。分别检查空白和已恢复的路由状态，核实真实输入音量及静音状态。必要时由主机仅将该卡输入默认值设为 `1.0`。保留用户选择和扬声器限音量设置，不提高 ADC 增益，不做单侧补偿。
2. **显式释放路由。** 未录音时，`HiFi` → `off` 和 `HiFi` → `HiFi-Playback` 均使 1,467 项控件完全复原。直接停止 WirePlumber 后，首次检查仍有 11 个控件接通。静音或挂起不等于断开 Mic。停服务前先切 `off`，检查 PCM 和控件，不要只看可能残留的路由名。AIF2/3 TX5/6 是共享状态的镜像，不要写入。
3. **录音后核对高通滤波器（HPF）。** 第 40 代两次录音切 `off` 后 11 项路由控件均复原，但 TX5/6 截止频率都从 4 Hz 变为 150 Hz 并保持。[编解码器驱动](https://github.com/Kumar-Jy/linux/blob/578ad5fa057514e2f464c365b524a9489f522624/sound/soc/codecs/wcd934x.c#L5032-L5084)上电后设为 150 Hz，断电前读的是当前值而非原值。两次均由测试工具恢复。测试前按控件名称记录原值。回退时先确认声卡身份、PCM 全闭且路由已断开，再仅将有变化的截止频率恢复至记录值，复核全量快照。不要在 UCM 中写死 4 Hz。
4. **观察停录过程。** 5 秒采集客户端停止约 151 ms 后出现一次 TX5 [中断](https://github.com/Kumar-Jy/linux/blob/578ad5fa057514e2f464c365b524a9489f522624/sound/soc/codecs/wcd934x.c#L2277-L2310)，`0x6` 同时表示欠载和端口关闭。未见对应的用户态 XRUN。8 秒测试未复现，但第 41 代再次出现该告警。对比自然结束和主动终止，记录 PCM 关闭、静音及配置切换的时间，核对帧数与 XRUN。若流中报错、告警重复或清理失败，停止测试。复测空闲功耗、多次切换、冷启动和休眠恢复。出现回归时恢复已知可用的播放配置。

### SLPI

导入器只检查小端 ELF32 文件前缀，不验证镜像完整性、签名和板级兼容性。不要将拆分镜像直接改名。部署前须审查配套的 Hexagon 文件系统、设备专属校准、注册数据访问和 FastRPC/SSC 服务。不要复制其他设备的校准数据。单独获准测试启动后，先确认 SLPI 运行稳定、无崩溃或无线回归，再验证传感器对物理变化的响应、休眠恢复和待机耗电。异常时回退到原启动项。

## 核对 UPower 充放电状态

[7.3.11 电量计](https://github.com/Kumar-Jy/linux/blob/578ad5fa057514e2f464c365b524a9489f522624/drivers/power/supply/qcom_bms/qcom_fg.c#L1152-L1153)已按充电为正上报。请保留 UPower 的负电流判断，它不会控制充电硬件。

在电池未满时，对照 `/sys/class/power_supply/` 下内置电池的 `status`、`current_now`（µA）、`capacity` 与 `upower -d` 中的对应设备。在接电前、接电且电流稳定后、拔线后分别取样，观察数分钟的电量趋势。接电时供电功率仍可能低于平板功耗。只有确认电池确实在充电、电流持续为负且 UPower 一直误报放电时，才重新评估变通方案。
