# Iris video on Xiaomi Pad 5

[简体中文](VIDEO.zh.md) · [Board options](README.md#board-options)

**Leave firmware boot off.** This is an investigation of `7.4.0-krjy` at `429a668e`, not a hardware pass. A working Adreno GPU, two video nodes and an installed image do not establish VPU operation.

## Why both opens fail

On 2026-10-21 Kumar-Jy [ported the VPU5 sequence](https://github.com/Kumar-Jy/linux/commit/938a6f66ab65e3b915037576d400438697532990) and added the gate. The commit reports that missing SM8150 initialization in the 7.3 rework caused register accesses to hang the MMSS bus and stall CPU 5. It restores clock ungating, register bases, legacy queues and secure PAS resume. This is historical risk, not evidence of a current hang or bad firmware.

The [parameter](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/drivers/media/platform/qcom/iris/iris_vidc.c#L26-L29) defaults to false. [iris_open](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/drivers/media/platform/qcom/iris/iris_vidc.c#L167-L200) returns `-EACCES` **before** selecting decoder or encoder, resuming power or initializing the core. Changing permissions will not fix this denial. Once allowed, even an automatic probe can start the firmware. There is no decoder-only switch.

The [Arch recipe](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/packages/linux-nabu-74/PKGBUILD#L75-L77) installs `options qcom_iris allow_fw_boot=1 cached_capture=1`. Building the kernel in Nix does not install this distribution policy. [cached_capture](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/drivers/media/platform/qcom/iris/iris_vb2.c#L19-L33) affects legacy H.264/HEVC/VP9 CAPTURE MMAP buffers; it is not the gate.

## What the driver can do

SM8150 uses [legacy VPU5, HFI Gen1](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/drivers/media/platform/qcom/iris/iris_platform_vpu2.c#L150-L174) and stateful V4L2 M2M, not the stateless Request API. Compare compressed [decoder OUTPUT](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/drivers/media/platform/qcom/iris/iris_platform_vpu2.c#L53-L58) and [encoder CAPTURE](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/drivers/media/platform/qcom/iris/iris_venc.c#L82-L96) with [Gen1 session setup](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/drivers/media/platform/qcom/iris/iris_hfi_gen1_command.c#L261-L286).

| Codec | Decode evidence on SM8150 | Encode on this driver |
| --- | --- | --- |
| H.264 | [FFmpeg 1080p](https://github.com/Kumar-Jy/linux/commit/4073baf9f031607fcfeeed70d9cba11e179f2e3c) | NV12 input, H.264 advertised; unverified |
| HEVC | Same 1080p report; start with Main 8-bit | NV12 input, HEVC advertised; unverified |
| VP9 | [Repeated 320×240 and 640×360 tests](https://github.com/Kumar-Jy/linux/commit/12a8734637f7da6a7990c7494573f8bbeed03d79); start with Profile 0 | No VP9 output format |

The [7.4 tree](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/STATUS.md#L36) reports all three decoders. It includes fixes for [dual power domains](https://github.com/Kumar-Jy/linux/commit/865ed7fc51ee2630f742bb5196e50ff559a6fc9e), VP9’s 11-buffer minimum (short allocations previously caused a fatal firmware error), [late responses on close](https://github.com/Kumar-Jy/linux/commit/8d0d7ac834708b1749cff672c6a31d2b3ca9b8ba) and [post-sleep timeouts](https://github.com/Kumar-Jy/linux/commit/d5fcd2afa27a01fd3d1e1b2145e7d6c36473a035). [Runtime autosuspend is forbidden](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/drivers/media/platform/qcom/iris/iris_probe.c#L360-L367); [sleep teardown requires no open instances](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/drivers/media/platform/qcom/iris/iris_hfi_common.c#L138-L148). Check idle power and close clients before sleep.

## Preflight without opening any video device

The [Nabu DT](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/arch/arm64/boot/dts/qcom/sm8150-xiaomi-nabu-iris.dtsi#L101-L105) requests `qcom/sm8150/xiaomi/nabu/venus.mbn`. The [loader](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/drivers/media/platform/qcom/iris/iris_firmware.c#L174-L240) checks the reserved region, loads via MDT and asks secure firmware to authenticate and reset PAS 9. Presence is not proof of authentication or HFI compatibility. Do not substitute another SoC’s Venus image, load another driver or bypass authentication.

A [separate Ubuntu port](https://github.com/Kumar-Jy/nabu-iris/blob/e32ecfcdc71ffd55e1d678cdc1a44ff7b1c6883c/firmware/NOTICE.md) records a 1,159,200-byte image. The digest below is a comparison point from a **different kernel baseline**, not a vendor guarantee. Review the source and [rights](THIRD_PARTY.md) independently. Do not download, publish or accept an unknown blob just to match a test.

With the [module](modules/iris.nix) imported and private firmware already supplied, the following only requests a system build check. It adds no driver options:

```nix
hardware.xiaomi-nabu.iris = {
  firmwareSha256 = "9d4af65d7ede845e900f1b29ff425b7a8e2947056e695e246e58a2091445a085";
  allowFirmwareBoot = false;
  cachedCapture = false;
};
```

The [check](modules/check-venus.sh) hashes the merged `hardware.firmware` image (raw first, otherwise decompressed `.zst`). Missing, empty, corrupt or mismatched inputs fail. `nix eval` alone does not execute checks. Review any mismatch before considering a different digest. Confirm the effective DT, firmware search path, command line and modprobe rules; this is not runtime enforcement.

```bash
uname -r
for f in /sys/class/video4linux/video*/name /sys/module/qcom_iris/parameters/{allow_fw_boot,cached_capture} /sys/module/firmware_class/parameters/path; do
  [ -r "$f" ] && printf "%s: %s\n" "$f" "$(< "$f")"
done
modprobe -c | grep -E "^options qcom[-_]iris "
ffmpeg -hide_banner -decoders | grep v4l2m2m
ffmpeg -hide_banner -encoders | grep v4l2m2m
```

Expect `allow_fw_boot=N` with the stock module loaded and no override. No matching modprobe line is normal. A missing sysfs parameter is not a pass. Do **not** scan with `v4l2-ctl`, `vainfo`, GStreamer or a player during preflight.

When `firmware_class` points to the system firmware tree, compare the candidate image without opening the device. Stop and resolve provenance if there is no result, an error or another search path.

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

## Hardware trial only after separate approval

1. First verify independent recovery and retain a known-good generation. Review the exact kernel, DTB and firmware together. Use a separate test generation without desktop or automatic media probes. Do not change live sysfs, reload drivers or switch the running system. A timeout cannot recover a wedged bus.
2. Only after that review, changing `allowFirmwareBoot` to `true` with the approved digest generates a stage-2 modprobe rule for `qcom_iris`. Leave `cachedCapture` off initially. There is no forced module load. A built-in or initrd-loaded driver will not pick up that rule; stop if the effective gate is not `Y` after a test boot. Check kernel logs separately during each step.
3. Use `v4l-utils` and FFmpeg. Set `DEC` and `ENC` to the paths corresponding to the sysfs names `qcom-iris-decoder` and `qcom-iris-encoder`. Never assume video indices. Each command below is a separate test, not a batch. Even the first query can start firmware. FFmpeg may probe other nodes.

```sh
v4l2-ctl -d "${DEC:?}" --list-formats-out --list-formats
```

Try a trusted short 640×360 8-bit 4:2:0 clip, then HEVC Main and VP9 Profile 0 individually. Use the corresponding `hevc_v4l2m2m` or `vp9_v4l2m2m` decoder and matching input. Compare decoded frame count, order and visible content against the software decoder. Require the expected Iris device in the verbose log, no fallback, clean drain and repeatable close/reopen.

```sh
ffmpeg -v verbose -xerror -c:v h264_v4l2m2m -i sample-h264.mp4 -map 0:v:0 -an -f null -
```

Only after stable decode, separately test the encoder with a synthetic source in a scratch directory. Require a real bitstream that software can decode into 60 good frames. For HEVC replace `h264_v4l2m2m`, `h264` and `.h264` with the HEVC equivalents. Do not infer encode from decode or from format enumeration.

```sh
v4l2-ctl -d "${ENC:?}" --list-formats-out --list-formats
ffmpeg -n -v verbose -xerror -f lavfi -i testsrc2=size=640x360:rate=30 -frames:v 60 -pix_fmt nv12 -c:v h264_v4l2m2m -b:v 1M -f h264 trial.h264
ffmpeg -v info -xerror -c:v h264 -i trial.h264 -f null -
```

Stop on authentication, HFI, IOMMU, buffer or session errors, stalls, watchdogs, corruption, abnormal heat or resume failure. Do not keep retrying. Boot the protected generation, remove the experiment and verify `N` again. After clean repeated sessions, close all clients, compare idle power, suspend/resume and retest before increasing resolution or trying 10-bit. Reassess after every kernel, DTB or firmware change.

## Application support

The [pinned nixpkgs](nixpkgs.nix) ARM64 recipes enable V4L2 M2M in FFmpeg 9.1 and V4L2 in GStreamer Good 1.28.9. Check the host build separately. Listing wrappers is not a hardware test. GStreamer’s `video4linux2` plugin needs device probing to expose elements such as `v4l2h264dec`; check after approval using a fresh private registry. Do not substitute `v4l2sl*` stateless elements.

Freedreno and Turnip do not provide Iris VA-API. The separate experimental [iris-vaapi decoder](https://github.com/Kumar-Jy/iris-vaapi/blob/151d481de4cec796bfb419fa79c66c5ebf9c8559/README.md) needs compatible libva, DRM, a system DMA heap and the decoder. Its Main10/Profile 2 reports depend on P010 and a matching stack; its conformance tests still report failures. Only consider `cachedCapture = true` as a separate [VA-API comparison](https://github.com/Kumar-Jy/linux/commit/0a25d34e33aefe3652b10d8a5d47ea8bde0712e3) after a baseline. No backend, browser flags, global libva overrides or device permissions are installed. Check actual playback, not just `VAEntrypointVLD` in `vainfo`.
