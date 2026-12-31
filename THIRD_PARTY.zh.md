# 第三方声明与再分发

[English](THIRD_PARTY.md) · [接入说明](README.zh.md)

[CC0-1.0](LICENSE) 仅适用于原创内容。本仓库不附带内核、固件或校准数据。软件包的许可字段和公开下载地址本身都不授予再分发权。

## 代码与构建输入

- [nixpkgs](https://github.com/NixOS/nixpkgs/blob/c4761e97a7a1219b83355ea42658cecc5f6d9b40/COPYING) 提供 MIT 许可的 NixOS 模块系统和构建工具。各软件包仍适用各自的许可。
- [内核配方](kernel.nix) 使用主机的 nixpkgs 构建 [Kumar-Jy/linux](https://github.com/Kumar-Jy/linux/tree/578ad5fa057514e2f464c365b524a9489f522624)，不依赖 6.17 对照环境。

通过公共缓存等方式分发内核二进制前，须遵守 [GPLv2 第 3 条](https://www.gnu.org/licenses/old-licenses/gpl-2.0.html#section3)。提供完整的对应源码，包括补丁、配置、构建及安装脚本，并保留所需声明。将对应源码与二进制放在一起供接收者获取，仅列出修订号不等于提供源码。

## 麦克风和 SLPI

板级配置依据 [map220v 在 nabu-pkgs 中记录的麦克风映射](https://github.com/Kumar-Jy/nabu-pkgs/blob/7038e805ef3a6582645d2c04d9dff2175eccad84/packages/alsa-ucm-conf-xiaomi-nabu/HiFi.conf)和在 nabu 上核实的控件编写。不附带该软件包、其扬声器参数或会话策略。
[固件源目录](https://gitlab.nura.eco/panpanpanpan/nabu-firmware/-/tree/d15fc36a670ef186ca32cdbc3e940ab18bcc2505)列有 SLPI 镜像和 Hexagon 文件，尚未确认再分发授权。仅使用合法取得、适用于本板的完整镜像。不要将镜像、派生输入和输出发送到远程构建机或公共缓存。

## 固件核查：仅适用于 6.17 对照版本

从 [nabu-firmware `1`](https://gitlab.nura.eco/panpanpanpan/nabu-firmware/-/commit/d15fc36a670ef186ca32cdbc3e940ab18bcc2505) 安装的 11 个设备文件中，3 个与 [linux-firmware 20260810](https://gitlab.com/kernel-firmware/linux-firmware/-/blob/20260810/WHENCE) 中的文件 SHA-256 相同。若符合授权条件，优先取用对应的上游文件并遵守完整条款。结论不适用于其他版本或整个压缩包。

- **GPU：** [`a640_gmu.bin`](https://gitlab.com/kernel-firmware/linux-firmware/-/blob/20260810/WHENCE#L6633)：仅限二进制形式及高通平台。须随附 `.txt` 格式协议并保留声明。[LICENSE.qcom](https://gitlab.com/kernel-firmware/linux-firmware/-/blob/20260810/LICENSES/LICENSE.qcom) · [NOTICE.qcom](https://gitlab.com/kernel-firmware/linux-firmware/-/blob/20260810/LICENSES/NOTICE.qcom)
- **功放：** `cs35l41-dsp1-spk-prot.wmfw` 匹配 [`v6.51.0/halo_cspl_RAM_revB2_29.53.0.wmfw`](https://gitlab.com/kernel-firmware/linux-firmware/-/blob/20260810/WHENCE#L8306)，而非同名文件。仅限 Cirrus 设备，分发时须完整、未经修改，并附协议与声明。[LICENSE.cirrus](https://gitlab.com/kernel-firmware/linux-firmware/-/blob/20260810/LICENSES/LICENSE.cirrus)
- **尚未确认：** [`modemuw.jsn`](https://gitlab.com/kernel-firmware/linux-firmware/-/blob/20260810/WHENCE#L6768) 与 QCM2290 的 JSON 一致。高通明确授权的是二进制代码，不能据此认定该文本文件也在授权范围内。

```text
3ff0c02708bbe78641db887fa62f3a7f9337934d0c2ce0b961ef7c43172591d2  a640_gmu.bin
d1bea27e41001024eb3878276292b5bcc0cda4484ffced0880e12c03ec9bac2c  cs35l41-dsp1-spk-prot.wmfw
e75d94b61df3e86c5b3f7a976d93f726cb85f2b897a8ea80a0924b9bb9c1a3bf  modemuw.jsn
```

以下文件尚未找到匹配的授权：`a630_sqe.fw`、`a640_zap.mbn`、`adsp.mbn`、`cdsp.mbn`、`modem.mbn`、`venus.mbn`、`wlanmdsp.mbn` 和 `novatek_nt36523_fw.bin`。触控文件与解码后的 [Android 手写笔固件](https://github.com/dev-harsh1998/android_kernel_xiaomi_nabu/blob/1171f23c9e767445cfa9a0a427b9771317b5875a/firmware/novatek_nt36523_fw01_pen.bin.ihex) 一致，存放在内核源码树中不代表适用 GPL。通用 [WCN3990](https://gitlab.com/kernel-firmware/linux-firmware/-/blob/20260810/WHENCE#L3773) 文件另计，见 [ath10k 条款](https://gitlab.com/kernel-firmware/linux-firmware/-/blob/20260810/LICENSES/LICENSE.QualcommAtheros_ath10k)。

未经授权，不要把设备文件、合并后的固件、initrd 或系统闭包发送到远程构建机或公共缓存。即使不启用早期触控或协处理器服务，默认 initrd 仍会请求上述两份授权未明的 GPU 文件。
