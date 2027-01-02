# Xiaomi Pad 5 (nabu) on NixOS

[简体中文](README.zh.md) · [Validation guide](TESTING.md)

**Experimental Linux 7.4.0 profile for Xiaomi Pad 5 only** (`xiaomi,nabu`, `qcom,sm8150`). Not for Pad 5 Pro. This module extends your NixOS host. It is not an image or an installer. Keep an independent recovery path and a known working boot entry.

## Add the module

Place this checkout next to your host module as `xiaomi-nabu/`. If you already have matching firmware packages, import [default.nix](default.nix) and keep using your packages. Otherwise, the following example uses a separate directory of legally obtained firmware.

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

For flakes, use `nabu.nixosModules.xiaomi-pad-5` from your pinned input instead of the local import. The module uses your nixpkgs. Provide firmware as a separate package or private input accessible to the evaluator. Never commit the blobs. Files added to the Nix store may be readable by other users. Exclude them from public caches and remote builders unless authorized.

[The local recipe](firmware.nix) expects a flat directory of uncompressed files. Required:

```text
a630_sqe.fw     a640_gmu.bin     a640_zap.mbn     novatek_nt36523_fw.bin     adsp.mbn
```

For the optional remote processor services, also supply `cdsp.mbn`, `modem.mbn` and `wlanmdsp.mbn`. The recipe can also install `modemuw.jsn`, `venus.mbn` and `cs35l41-dsp1-spk-prot.wmfw`. It does not supply speaker calibration. Keep generic WCN3990 firmware available. The [build check](modules/firmware.nix) rejects missing or empty required files in the merged firmware tree (raw or `.zst`). It does not verify compatibility or redistribution rights.

## Try 7.4 without changing the lock file

Keep 7.3.11 on `main` as the fallback. This branch pins the [commit](https://github.com/Kumar-Jy/linux/tree/429a668ef3e9f93d0f482ddc62ffb33f5b238635) named in the upstream 7.4.0-1 release notes. The [charger update](https://github.com/Kumar-Jy/linux/commit/294599cb6e2170f5c3e54cfe50bc6d93c2f2c78a) sets a 3 A PMIC fast-charge limit and shortens the automatic charger detection (APSD) retry window to 5 s. These settings are not measurements of current or negotiation time. Boot and charging still need testing on hardware.

If the host already locks its `nabu` input to a working 7.3.11, try this temporary override from the host flake root once the branch is published. Replace `HOST` with the configuration name. Leave other inputs, firmware and audio settings unchanged:

```sh
nix eval --raw --no-write-lock-file --override-input nabu github:Mooling0602/nixos-hardware-xiaomi-nabu/7.4 \
  .#nixosConfigurations.HOST.config.boot.kernelPackages.kernel.modDirVersion
```

Expect `7.4.0-krjy`. This only evaluates; it does not build or install. For the actual test, replace `7.4` in the URL with a reviewed **commit of this repository** to avoid branch drift. If the host also pins a kernel package, make sure it uses the same input. Removing the override should return `7.3.11-krjy`. Changing the running kernel requires a reboot; preserve and protect the old boot entry first. See [device acceptance](TESTING.md#device-acceptance).

## Optional prebuilt kernel

The module does not enable a cache. To request the same kernel as CI, use the following host module with your pinned `nabu` flake input in scope. Keep your firmware configuration. Add the cache settings only if you trust this signing key; they must be active **before** the build.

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

A public cache is not proof of a published build. Check availability with `nix build --dry-run` before rebuilding. Extra kernel patches, a different configuration or a different store path may still require compilation. See [CI, retention and corresponding source](TESTING.md).

## What the profile changes

The defaults select `aarch64-linux`, the [board kernel](kernel.nix), `qcom/sm8150-xiaomi-nabu.dtb`, graphics and the wireless regulatory database. The initrd explicitly requests three GPU firmware files. The generic PC module set is off by default. Add any drivers needed for your own storage or unlock devices. If you override the kernel, recheck built-in UFS, display drivers and the DTB.

Configure your root filesystem and boot loader separately. With systemd-boot, check `boot.loader.systemd-boot.installDeviceTree`. No network manager, Bluetooth policy, desktop or power-key behavior is selected.

## Built-in audio

A normal import enables PipeWire, WirePlumber, ALSA and PulseAudio compatibility, and the [board UCM profiles](ucm.nix). No audio option or mixer script is needed. Supply `adsp.mbn` with the other firmware. The build checks for this file but cannot verify amplifier protection or calibration.

`HiFi` provides speakers and stereo capture. `HiFi-Playback` keeps playback available if capture probing fails. Both profiles connect the speaker path before probing and disconnect it on profile exit. They set a soft ramp, not amplifier gain. Initial software levels apply only to the built-in card; saved levels take precedence.

- **Existing systems:** if the host already manages speaker routing, keep the explicit `audio.ucmPackage = pkgs.callPackage ./xiaomi-nabu/ucm.nix { };` under `hardware.xiaomi-nabu`. To migrate, remove that override and the old speaker script together. Remove rules that bypass UCM. Never run two mixers for the same path.
- **Opt out:** set `hardware.xiaomi-nabu.audio.ucmPackage = null;` to leave the audio stack to the host. An explicit PulseAudio server or disabled PipeWire audio or WirePlumber also prevents board integration.

Audio validation on 7.3.11 does not replace [playback and capture tests on 7.4](TESTING.md#host-integration-checks).

## Board options

All options below are under `hardware.xiaomi-nabu`.

| Option | Default | Purpose |
| --- | --- | --- |
| `earlyTouch.enable` | `false` | Include SPI, Novatek touch and firmware in the initrd. This does not provide an unlock UI. |
| `remoteproc.enable` | `false` | Run `tqftpserv` and start `rmtfs` when the Qualcomm memory device is available. Do not duplicate existing services. |
| `wifiShutdown.enable` | `false` | Try removing modular `ath10k_snoc` at shutdown if warm reboots hang. Busy modules may not unload. |
| `audio.ucmPackage` | [Board UCM](ucm.nix) | Replace the audio profiles or set `null` to opt out of the audio defaults. |
| `iris.firmwareSha256` | `null` | Check the merged Venus image without allowing boot. See [Iris preflight and risks](VIDEO.md). |
| `iris.allowFirmwareBoot` | `false` | Reviewed trials only. Requires a firmware digest. Probing either node could hang the system. |
| `iris.cachedCapture` | `false` | Trial cacheable CAPTURE MMAP buffers separately. Requires firmware boot permission. |

### Experimental SLPI package

- **Sensors:** [slpi-firmware.nix](slpi-firmware.nix) packages one private, uncompressed nabu image with `pkgs.callPackage ./xiaomi-nabu/slpi-firmware.nix { image = ./private/slpi_nb.mbn; }`. This example only produces a package. **Do not add it to `hardware.firmware` yet:** the kernel can start SLPI automatically, even without `remoteproc.enable`. The sensor registry and userspace are not included.

SLPI remains unverified. See [validation](TESTING.md#slpi) and [provenance](THIRD_PARTY.md#microphone-and-slpi).

See [validation and rollback](TESTING.md) before deployment. The separate `6.17` branch is a comparison profile, not a dependency.

## License

Unless otherwise noted, the original Nix modules, packaging logic, scripts and documentation are dedicated to the public domain under [CC0-1.0](LICENSE). Third-party code, kernels and firmware keep their own licenses. Read the [third-party notices and redistribution limits](THIRD_PARTY.md) before publishing binaries.
