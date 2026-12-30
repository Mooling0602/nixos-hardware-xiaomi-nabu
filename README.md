# Xiaomi Pad 5 (nabu) · NixOS on Linux 6.17

[简体中文](README.zh.md)

For **Xiaomi Pad 5** (`xiaomi,nabu`, `qcom,sm8150`), not Pad 5 Pro. This is a hardware module for an existing NixOS host, not an installer or a bootable image. The 6.17 profile is a fixed comparison point, not a recommendation to deploy an old kernel.

## Choose one entry point

Place this directory beside your host configuration as `xiaomi-nabu/`. To reproduce the reference package selection:

```nix
{
  imports = [ ./xiaomi-nabu/baseline.nix ];
  # hardware.xiaomi-nabu.remoteproc.enable = true;
  # hardware.xiaomi-nabu.wifiShutdown.enable = true;
}
```

| Local import | Flake output | Who supplies the kernel and firmware? |
| --- | --- | --- |
| [default.nix](default.nix) | `nixosModules.xiaomi-pad-5` | You supply matching `boot.kernelPackages` and `hardware.firmware`. Generic kernels may lack the DTB or drivers. |
| [baseline.nix](baseline.nix) | `nixosModules.xiaomi-pad-5-baseline` | The [pinned provider](provider.nix) selects the 6.17 kernel and firmware without importing a host. It disables the generic initrd driver set and TPM support. Do not use this entry for TPM unlock. |

Both default to `aarch64-linux`, `qcom/sm8150-xiaomi-nabu.dtb`, `hardware.graphics.enable = true` and `hardware.wirelessRegulatoryDatabase = true`. They add early UFS loading, panel and backlight drivers and three Adreno firmware paths to the initrd. The touchscreen needs `nt36523_ts` and `novatek/novatek_nt36523_fw.bin` after boot.

Supply your own root filesystem and boot loader. Pass the matching DTB; for systemd-boot check `boot.loader.systemd-boot.installDeviceTree`. Keep a recovery path. Neither entry selects a network manager, desktop or audio routing, or writes amplifier gain.

## Optional hardware services

Both [options](services.nix) default to `false`. Enable them independently, only on a matching host.

- `hardware.xiaomi-nabu.remoteproc.enable`: try this if Qualcomm remote processors report missing file or firmware services. Starts `tqftpserv` and, when `/dev/qcom_rmtfs_mem1` exists at startup, `rmtfs`. Requires QRTR, kernel PD mapping and compatible firmware. Check unit logs and remote processor state, then retest without these units if the host already supplies them.
- `hardware.xiaomi-nabu.wifiShutdown.enable`: for warm reboot hangs with modular `ath10k_snoc`. The shutdown target requests removal of `ath10k_snoc` and `ath10k_core` if the former is loaded. No switch-time `ExecStop` hook. Busy modules may fail to unload. Compare repeated warm reboots with and without it; leave it off once the driver no longer hangs.

## Reproduce the checks

Run here with `nix-command`, flakes, nixfmt and all three source snapshots cached. The final check also needs Bash, jq, kmod and the existing kernel, modules and merged firmware outputs. A cache miss is not a pass.

```sh
nixfmt --check *.nix tests/*.nix
for f in *.nix tests/*.nix; do nix-instantiate --parse "$f" >/dev/null || exit 1; done
nix flake check --offline --no-build --no-write-lock-file "path:$PWD"
nix eval --offline --option allow-import-from-derivation false --json --file tests/eval.nix
bash tests/check-cache.sh
```

- **Passed:** formatting, syntax, flake exports and [offline evaluation](tests/eval.nix) of defaults, overrides, optional units, initrd and system derivations. The test root is a placeholder; **do not deploy it**.
- **Present in cache:** [checks](tests/check-cache.sh) for Image, DTB, selected storage, display, touch, wireless, audio and remote processor drivers, and GPU, touch, DSP, video and Wi-Fi firmware. This is file evidence only.
- **Not tested:** a new build, initrd contents, boot or shutdown, display, touch, GPU acceleration, Wi-Fi, Bluetooth, audio, remote processors, charging, suspend or cameras.

## Kernel-only builds and Cachix

Run this Bash example from the checkout on native `aarch64-linux`, for example a [GitHub Actions runner](https://docs.github.com/en/actions/reference/runners/github-hosted-runners) labeled `ubuntu-24.04-arm` with Nix installed and `nix-command` enabled. Check free space first. The build may exceed the runner’s disk or [time limit](https://docs.github.com/en/actions/reference/limits). It does not build an initrd or push anything.

```bash
set -euo pipefail
outputs=$(nix build --no-link --print-out-paths -f provider.nix boot.kernelPackages.kernel.out boot.kernelPackages.kernel.modules)
mapfile -t paths <<< "$outputs"
[[ ${#paths[@]} == 2 ]]
closure=$(nix-store -qR "${paths[@]}" | sort -u)
printf '%s\n' "$closure"
[[ "$closure" == "$(sort -u <<< "$outputs")" ]]
```

This selects only the kernel and modules from [the provider](provider.nix), not its firmware packages. The cached 6.17 runtime closure contained only those two paths; this was not a fresh build.

The check stops on extra dependencies. Also inspect the final kernel configuration (`CONFIG_EXTRA_FIRMWARE`) and the output contents for embedded blobs. Follow the [source and license requirements](THIRD_PARTY.md). Keep firmware and initrd assembly local. The host must request the same store paths for cache hits: match nixpkgs, patches, configuration and overlays, not just the kernel version.

For an approved release only, use `printf '%s\n' "$outputs" | cachix push "$CACHE_NAME"` with those verified paths. [Cachix pushes dependencies too](https://docs.cachix.org/pushing). Avoid store-wide watching and [automatic pushes](https://docs.cachix.org/continuous-integration-setup/github-actions); give a cache-scoped write token only to a trusted, protected publishing step, never to pull requests. Configure the cache URL and trusted public key on the consuming host, not in this module.

## Check the UPower battery state

The [6.17 gauge](https://gitlab.com/sm8150-mainline/linux/-/blob/v6.17.0-sm8150/drivers/power/supply/qcom_fg.c#L717-740) already converts charging current to a positive value. Leave out the [legacy workaround](https://github.com/scorpiofifth/xiaomi-nabu-flake/blob/fbb79cb54e3511cf525942523ae6431351d03d61/overlays/upower/no-negative-current-check.patch). It changes state reporting, not charging.

While below full charge, compare the internal battery’s `status`, `current_now` (µA) and `capacity` under `/sys/class/power_supply/` with the corresponding device in `upower -d`. Repeat before connection, after the current settles and after unplugging. Check the capacity trend over several minutes. A cable can supply less power than the tablet consumes. Revisit the workaround only if charging is confirmed but the current stays negative and UPower consistently reports discharge.

## Sources

The provider uses only the package overlay from [nabu-system](https://github.com/Mooling0602/nabu-nixos-wm/tree/f1e7199f9faad625d4ffa7af666b149f6154d621/pkgs) and its nixpkgs lock `83199d0d373dd3ac2b9a1996b1d0263f76ab7a4c`. The kernel is [v6.17.0-sm8150](https://gitlab.com/sm8150-mainline/linux/-/tree/v6.17.0-sm8150) with the snapshot patches and config. It supplies `linux-firmware 20260810` and [nabu-firmware](https://gitlab.postmarketos.org/panpanpanpan/nabu-firmware) version `1`. The evaluation host’s nixpkgs `c4761e97a7a1219b83355ea42658cecc5f6d9b40` adds `wireless-regdb 2026.09.03`. No firmware or kernel patches are bundled. Check upstream licensing before redistribution.

## License

Unless otherwise noted, the original Nix modules, packaging logic, scripts and documentation are dedicated to the public domain under [CC0-1.0](LICENSE). Third-party code, kernels and firmware keep their own licenses. Read the [third-party notices and redistribution limits](THIRD_PARTY.md) before publishing binaries.
