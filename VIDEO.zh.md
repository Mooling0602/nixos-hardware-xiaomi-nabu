# 小米平板 5 的 Iris 视频编解码

[English](VIDEO.md) · [板级选项](README.zh.md#板级选项)

**保持固件启动关闭。** 本文核查的是 `429a668e` 对应的 `7.4.0-krjy`，并非真机验收报告。Adreno 正常、两个视频节点已注册且镜像存在，都不能证明 VPU 可用。

## 为什么两个节点都打不开

2026-10-21，Kumar-Jy 在[移植 VPU5 初始化流程](https://github.com/Kumar-Jy/linux/commit/938a6f66ab65e3b915037576d400438697532990)时加入开关。提交说明记录，7.3 重构缺少 SM8150 初始化，访问寄存器会挂起 MMSS 总线、卡住 CPU 5。该提交恢复时钟解门控、寄存器基址、旧队列及安全 PAS 状态恢复。这是历史风险，不证明当前版本一定卡死或固件有误。

[参数](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/drivers/media/platform/qcom/iris/iris_vidc.c#L26-L29)默认为假。[iris_open](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/drivers/media/platform/qcom/iris/iris_vidc.c#L167-L200) 在区分解码器与编码器、恢复供电和初始化核心**之前**就会返回 `-EACCES`。改权限不能解除此限制。放行后，即使自动探测也可能启动固件，不能只放行解码器。

[Arch 打包脚本](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/packages/linux-nabu-74/PKGBUILD#L75-L77) 安装 `options qcom_iris allow_fw_boot=1 cached_capture=1`。用 Nix 构建内核不会继承这项发行版策略。[cached_capture](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/drivers/media/platform/qcom/iris/iris_vb2.c#L19-L33) 影响旧平台 H.264、HEVC、VP9 的 CAPTURE MMAP 缓冲区，并非启动开关。

## 能力与证据

SM8150 使用 [legacy VPU5、HFI Gen1](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/drivers/media/platform/qcom/iris/iris_platform_vpu2.c#L150-L174) 和有状态 V4L2 M2M，不是无状态 Request API。参见[解码器 OUTPUT](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/drivers/media/platform/qcom/iris/iris_platform_vpu2.c#L53-L58)、[编码器 CAPTURE](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/drivers/media/platform/qcom/iris/iris_venc.c#L82-L96) 的压缩格式和 [Gen1 会话初始化](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/drivers/media/platform/qcom/iris/iris_hfi_gen1_command.c#L261-L286)。

| 格式 | SM8150 解码证据 | 本驱动编码能力 |
| --- | --- | --- |
| H.264 | [FFmpeg 1080p](https://github.com/Kumar-Jy/linux/commit/4073baf9f031607fcfeeed70d9cba11e179f2e3c) | 暴露 NV12 输入、H.264 输出，未实测 |
| HEVC | 同一份 1080p 报告；先测 Main 8 位 | 暴露 NV12 输入、HEVC 输出，未实测 |
| VP9 | [多次测试 320×240 和 640×360](https://github.com/Kumar-Jy/linux/commit/12a8734637f7da6a7990c7494573f8bbeed03d79)；先测 Profile 0 | 无 VP9 输出格式 |

[7.4 源码树](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/STATUS.md#L36)报告三种解码均已验证。该版包含[双电源域](https://github.com/Kumar-Jy/linux/commit/865ed7fc51ee2630f742bb5196e50ff559a6fc9e)、VP9 至少 11 个缓冲区（此前分配不足可导致固件致命错误）、[关闭后迟到响应](https://github.com/Kumar-Jy/linux/commit/8d0d7ac834708b1749cff672c6a31d2b3ca9b8ba)和[唤醒后超时](https://github.com/Kumar-Jy/linux/commit/d5fcd2afa27a01fd3d1e1b2145e7d6c36473a035)的修复。[运行时自动挂起被禁止](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/drivers/media/platform/qcom/iris/iris_probe.c#L360-L367)，[系统休眠时仅在无打开实例时拆除核心](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/drivers/media/platform/qcom/iris/iris_hfi_common.c#L138-L148)。应检查空闲功耗，休眠前关闭客户端。

## 不打开视频设备的预检

[Nabu 设备树](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/arch/arm64/boot/dts/qcom/sm8150-xiaomi-nabu-iris.dtsi#L101-L105) 请求 `qcom/sm8150/xiaomi/nabu/venus.mbn`。[加载器](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/drivers/media/platform/qcom/iris/iris_firmware.c#L174-L240) 检查保留内存，经 MDT 加载，再由安全固件认证并复位 PAS 9。有文件不等于认证成功或与 HFI 兼容。不要替换为其他 SoC 的 Venus 镜像、叠加其他驱动或绕过认证。

[另一套 Ubuntu 移植](https://github.com/Kumar-Jy/nabu-iris/blob/e32ecfcdc71ffd55e1d678cdc1a44ff7b1c6883c/firmware/NOTICE.md) 记录了一个 1,159,200 字节的镜像。下方摘要来自**不同内核基线**，仅供对照，不是厂商保证。请独立核实来源及[授权](THIRD_PARTY.zh.md)。不要为通过检测而下载、发布或接受来源不明的固件。

导入[模块](modules/iris.nix)并提供私有固件后，下列配置仅要求构建系统时核验，不添加驱动参数：

```nix
hardware.xiaomi-nabu.iris = {
  firmwareSha256 = "9d4af65d7ede845e900f1b29ff425b7a8e2947056e695e246e58a2091445a085";
  allowFirmwareBoot = false;
  cachedCapture = false;
};
```

[检查脚本](modules/check-venus.sh)对合并后 `hardware.firmware` 中的镜像计算摘要（原始文件优先，否则解压 `.zst`）。缺失、为空、压缩损坏或摘要不符都会失败。仅 `nix eval` 不执行构建检查。若不匹配，先查清原因再考虑其他摘要。另需确认实际设备树、固件搜索路径、内核命令行和 modprobe 规则；这不是运行时强制校验。

```bash
uname -r
for f in /sys/class/video4linux/video*/name /sys/module/qcom_iris/parameters/{allow_fw_boot,cached_capture} /sys/module/firmware_class/parameters/path; do
  [ -r "$f" ] && printf "%s: %s\n" "$f" "$(< "$f")"
done
modprobe -c | grep -E "^options qcom[-_]iris "
ffmpeg -hide_banner -decoders | grep v4l2m2m
ffmpeg -hide_banner -encoders | grep v4l2m2m
```

原版模块已加载且无其他覆盖时，预期 `allow_fw_boot=N`。没有匹配的 modprobe 行是正常的；缺少 sysfs 参数则不能判为通过。预检时**不要**用 `v4l2-ctl`、`vainfo`、GStreamer 或播放器扫描。

如果 `firmware_class` 的搜索路径指向系统固件树，可在不打开设备的情况下核对候选镜像。无结果、命令报错或有其他搜索路径时，停止并核实实际来源。

```bash
set -o pipefail
fwroot=$(< /sys/module/firmware_class/parameters/path)
if [[ -n $fwroot ]]; then
  image="$fwroot/qcom/sm8150/xiaomi/nabu/venus.mbn"
  if [[ -f $image ]]; then
    sha256sum < "$image"
  elif [[ -f $image.zst ]]; then
    zstd -dc -- "$image.zst" | sha256sum
  fi
fi
```

## 仅在另行确认后进行真机试验

1. 先确认独立恢复方式可用，保留已知可启动的系统代。联合审核内核、DTB 与固件。使用无桌面、无自动媒体探测的独立测试代。不要写运行时 sysfs、重载驱动或切换当前系统。超时工具不能挽救挂死的总线。
2. 只有审核通过后，才可在已核准摘要基础上把 `allowFirmwareBoot` 改为 `true`，为 `qcom_iris` 生成正常系统阶段的 modprobe 规则。起初保持 `cachedCapture` 关闭。不强制加载模块。内建或在 initrd 已加载的驱动不会应用该规则；测试启动后实际开关不是 `Y` 就停止。每一步都要同步观察内核日志。
3. 使用 `v4l-utils` 与 FFmpeg。按 sysfs 名称 `qcom-iris-decoder`、`qcom-iris-encoder` 分别确定 `DEC`、`ENC` 的设备路径，不要假定节点编号。下列命令应逐条测试，不能批量执行。第一次查询就可能启动固件，FFmpeg 还可能探测其他节点。

```sh
v4l2-ctl -d "${DEC:?}" --list-formats-out --list-formats
```

先用可信的短片（640×360、8 位、4:2:0），再分别用对应的 `hevc_v4l2m2m`、`vp9_v4l2m2m` 测试 HEVC Main 和 VP9 Profile 0。与软件解码对比帧数、顺序和画面。详细日志须确认目标为 Iris，无软件回退，能正常排空、关闭并再次打开。

```sh
ffmpeg -v verbose -xerror -c:v h264_v4l2m2m -i sample-h264.mp4 -map 0:v:0 -an -f null -
```

解码稳定后再单测编码器，在临时目录使用合成信号源。必须产出能被软件解码为 60 帧正常画面的真实码流。测试 HEVC 时将 `h264_v4l2m2m`、`h264` 和 `.h264` 换为对应的 HEVC 名称。不能从解码或枚举格式推断编码成功。

```sh
v4l2-ctl -d "${ENC:?}" --list-formats-out --list-formats
ffmpeg -n -v verbose -xerror -f lavfi -i testsrc2=size=640x360:rate=30 -frames:v 60 -pix_fmt nv12 -c:v h264_v4l2m2m -b:v 1M -f h264 trial.h264
ffmpeg -v info -xerror -c:v h264 -i trial.h264 -f null -
```

若发生认证、HFI、IOMMU、缓冲区或会话错误，或出现卡顿、看门狗报警、花屏、异常发热、唤醒失败，立即停止，不要反复重试。启动受保护的回退代，移除实验配置，再确认 `N`。多次会话稳定后，先关闭全部客户端，对照空闲功耗、休眠唤醒并复测，再提高分辨率或测试 10 位。内核、DTB 或固件改变都需重新评估。

## 应用支持

[固定 nixpkgs](nixpkgs.nix) 的 ARM64 配方中，FFmpeg 9.1 启用 V4L2 M2M，GStreamer Good 1.28.9 启用 V4L2。主机实际构建需另查，列出封装器不代表硬件工作。GStreamer 的 `video4linux2` 插件需探测设备才能注册 `v4l2h264dec` 等元素；获准后用独立的新注册表测试。不要换成 `v4l2sl*` 无状态元素。

Freedreno 和 Turnip 不提供 Iris VA-API。独立实验性 [iris-vaapi 解码后端](https://github.com/Kumar-Jy/iris-vaapi/blob/151d481de4cec796bfb419fa79c66c5ebf9c8559/README.md) 还需兼容的 libva、DRM、系统 DMA heap 和解码节点。其 Main10/Profile 2 记录依赖 P010 与配套软件栈，一致性测试仍有失败。仅在已有基线后才考虑用 `cachedCapture = true` 单独做 [VA-API 对照](https://github.com/Kumar-Jy/linux/commit/0a25d34e33aefe3652b10d8a5d47ea8bde0712e3)。模块不安装后端、不改浏览器参数、全局 libva 设置或设备权限。要核实真实播放，不能只看 `vainfo` 中的 `VAEntrypointVLD`。
