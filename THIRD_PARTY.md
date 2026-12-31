# Third-party notices and redistribution

[简体中文](THIRD_PARTY.zh.md) · [Setup](README.md)

Only original work is covered by [CC0-1.0](LICENSE). The repository does not ship a kernel, firmware or calibration data. Neither a package’s license field nor a public download grants redistribution rights.

## Code and build inputs

- [nixpkgs](https://github.com/NixOS/nixpkgs/blob/c4761e97a7a1219b83355ea42658cecc5f6d9b40/COPYING) supplies the NixOS module system and build tools under MIT. Individual packages retain their own terms.
- [The kernel recipe](kernel.nix) builds [Kumar-Jy/linux](https://github.com/Kumar-Jy/linux/tree/578ad5fa057514e2f464c365b524a9489f522624) with the host’s nixpkgs. The 6.17 reference is not a dependency.

Before distributing kernel binaries, including through a public cache, comply with [GPLv2 §3](https://www.gnu.org/licenses/old-licenses/gpl-2.0.html#section3). Provide complete corresponding source, including patches, configuration and build and installation scripts, with the required notices. Keep a matching source release accessible alongside the binaries; a revision alone is not a source release.

## Microphone and SLPI

The optional profile uses the microphone mapping documented by [map220v in nabu-pkgs](https://github.com/Kumar-Jy/nabu-pkgs/blob/7038e805ef3a6582645d2c04d9dff2175eccad84/packages/alsa-ucm-conf-xiaomi-nabu/HiFi.conf) and controls observed on nabu. It does not ship that package, its speaker settings or its session policies.
The [firmware source tree](https://gitlab.nura.eco/panpanpanpan/nabu-firmware/-/tree/d15fc36a670ef186ca32cdbc3e940ab18bcc2505) lists an SLPI image and Hexagon files. No redistribution grant was established. Use only a legally obtained, complete image for this board. Keep the image, derivation inputs and outputs off remote builders and public caches.

## Firmware evidence: 6.17 reference only

Of the eleven device files installed from [nabu-firmware `1`](https://gitlab.nura.eco/panpanpanpan/nabu-firmware/-/commit/d15fc36a670ef186ca32cdbc3e940ab18bcc2505), three matched files in [linux-firmware 20260810](https://gitlab.com/kernel-firmware/linux-firmware/-/blob/20260810/WHENCE) by SHA-256. For permitted uses, obtain the exact upstream files and follow their full terms. Do not apply these findings to other versions or to the entire archive.

- **GPU:** [`a640_gmu.bin`](https://gitlab.com/kernel-firmware/linux-firmware/-/blob/20260810/WHENCE#L6633) — binary only, for Qualcomm platforms. Include the agreement as a `.txt` file and preserve notices. [LICENSE.qcom](https://gitlab.com/kernel-firmware/linux-firmware/-/blob/20260810/LICENSES/LICENSE.qcom) · [NOTICE.qcom](https://gitlab.com/kernel-firmware/linux-firmware/-/blob/20260810/LICENSES/NOTICE.qcom)
- **Amplifier:** `cs35l41-dsp1-spk-prot.wmfw` matches [`v6.51.0/halo_cspl_RAM_revB2_29.53.0.wmfw`](https://gitlab.com/kernel-firmware/linux-firmware/-/blob/20260810/WHENCE#L8306), not the same-named file. For Cirrus devices only; distribute complete and unmodified, with the agreement and notices. [LICENSE.cirrus](https://gitlab.com/kernel-firmware/linux-firmware/-/blob/20260810/LICENSES/LICENSE.cirrus)
- **Unresolved:** [`modemuw.jsn`](https://gitlab.com/kernel-firmware/linux-firmware/-/blob/20260810/WHENCE#L6768) matches QCM2290 JSON. The Qualcomm grant expressly covers binary code; do not assume it extends to this text file.

```text
3ff0c02708bbe78641db887fa62f3a7f9337934d0c2ce0b961ef7c43172591d2  a640_gmu.bin
d1bea27e41001024eb3878276292b5bcc0cda4484ffced0880e12c03ec9bac2c  cs35l41-dsp1-spk-prot.wmfw
e75d94b61df3e86c5b3f7a976d93f726cb85f2b897a8ea80a0924b9bb9c1a3bf  modemuw.jsn
```

No matching grant was established for `a630_sqe.fw`, `a640_zap.mbn`, `adsp.mbn`, `cdsp.mbn`, `modem.mbn`, `venus.mbn`, `wlanmdsp.mbn` or `novatek_nt36523_fw.bin`. The touch image matches the decoded [Android pen firmware](https://github.com/dev-harsh1998/android_kernel_xiaomi_nabu/blob/1171f23c9e767445cfa9a0a427b9771317b5875a/firmware/novatek_nt36523_fw01_pen.bin.ihex); its location in a kernel tree does not establish GPL coverage. Generic [WCN3990](https://gitlab.com/kernel-firmware/linux-firmware/-/blob/20260810/WHENCE#L3773) files are separate; see the [ath10k terms](https://gitlab.com/kernel-firmware/linux-firmware/-/blob/20260810/LICENSES/LICENSE.QualcommAtheros_ath10k).

Keep device files, merged firmware, initrds and system closures off remote builders and public caches unless authorized. The default initrd requests both unresolved GPU files even without early touch or remote processor services.
