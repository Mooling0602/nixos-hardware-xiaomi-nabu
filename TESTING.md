# Validation and rollback

[简体中文](TESTING.zh.md) · [Setup](README.md)

## Offline checks

Run at the checkout root with Bash, `nix-command`, flakes, jq, zstd, nixfmt, ShellCheck, actionlint, alsaucm and the [pinned nixpkgs](nixpkgs.nix) cached. This does not build Linux or activate a system.

```sh
bash ci/check.sh
```

These check module exports, defaults, requested kernel settings, overrides and [optional services](tests/features.nix). Feature tests use a substitute kernel. [Package tests](tests/optional.sh) parse UCM endpoints with a virtual card and check SLPI installation with synthetic data, without audio streams or real firmware. The test root is fictional. Do not deploy it.

With a cached [kernel source](kernel.nix) and real firmware packages, the test accepts `{ full = true; firmware = [ … ]; }` instead of `{}` to evaluate the kernel, initrd, system derivations and boot loader DTB path. A first fetch can be large. Full evaluation is not a build.

## Kernel builds and Cachix

On pushes to the original repository’s `main`, the [workflow](.github/workflows/kernel.yml) uses the **last commit’s subject** to select jobs. Prefixes are case-insensitive.

- `docs` and `chore` skip all jobs, with or without a scope or `!` (e.g. `docs:`, `chore!:`, `docs(kernel)!:`). GitHub may still show a skipped run.
- `ci(no-build):` and `ci(no-build)!:` run only `check`.
- All other subjects run `check`, build on [native ARM64](https://docs.github.com/en/actions/reference/runners/github-hosted-runners), audit the outputs and publish to `xiaomi-nabu`.

Split mixed pushes or end with a full-build commit if earlier changes need publishing. PRs targeting `main` always run only `check`. Manual runs ignore the subject and default to building without publishing.

`check` needs no cache token. [Release tests](tests/release.sh) use tiny fixtures and mocked uploads. Check disk space and [job limits](https://docs.github.com/en/actions/reference/limits). A full flake check may fetch Linux even with `--no-build`.

To reproduce a build without publishing, run on `aarch64-linux` from a clean checkout:

```bash
nix flake check --no-build --no-write-lock-file
nix build -L --no-link --print-out-paths '.#kernel^out,modules' .#kernel-source
GITHUB_STEP_SUMMARY=/dev/stdout bash ci/release.sh check
```

The [audit](ci/release.sh) checks Image, the board DTB, driver files, notices, final configuration and the exact runtime closures. Nonempty `CONFIG_EXTRA_FIRMWARE` or `CONFIG_INITRAMFS_SOURCE` blocks publication. This cannot establish licensing or detect arbitrary embedded bytes. Review source changes for blobs and [redistribution requirements](THIRD_PARTY.md). Never upload firmware, initrd, the development output or the system closure.

### Maintainer procedure

1. Protect `main` and review changes before merging or pushing. Restrict the GitHub `cachix` environment to `main`. Set `CACHIX_AUTH_TOKEN` only as an environment secret with write access to `xiaomi-nabu` alone. Only the publish step receives it.
2. Monitor account usage, including other caches and retained source pins. `NABU_MAX_MIB` limits a single publication to 700 MiB by default (total uncompressed NAR size), **not** the available storage.
3. The workflow checks the public key and current `main`, then pushes, pins and verifies source before binaries. It checks pin targets, signatures and remote contents. Updates are not atomic. On partial failure, inspect all three pins. To retry the current `main`, run **Nabu kernel** manually with `publish` enabled. Leave it unchecked for a build and audit without publication.

### Corresponding source and retention

The [source output](ci/source.nix) contains the original Linux tree and nixpkgs (including build and install scripts) as two `.tar.zst` archives, the revision, final `.config`, ordered patches, project recipe, COPYING and LICENSES. Each binary output carries upstream terms. The source pin is keyed by the kernel output hash. To retrieve it for a published revision, use its checkout or substitute the known kernel store path below. Use a host already trusting the [project cache](README.md).

```bash
kernel=$(nix eval --raw .#packages.aarch64-linux.kernel.outPath)
name=${kernel##*/}
source=$(cachix pins get xiaomi-nabu "nabu-source-${name%%-*}" --json |
  jq -er '.lastRevision | select(.orphaned == false) | .storePath')
nix copy --from https://xiaomi-nabu.cachix.org "$source"
printf '%s\n' "$source"
```

The [pins](https://docs.cachix.org/pins) `nabu-aarch64-linux-kernel` and `nabu-aarch64-linux-modules` protect only the newest revision each. Older binaries can remain available after losing protection. Never expire a corresponding source pin while either binary is distributed. Keep a backup. [Garbage collection](https://docs.cachix.org/garbage-collection) runs across caches when the account reaches its storage limit, not when a pin advances. No pin is deleted automatically by this workflow.

## Device acceptance

No row below has passed in full. See the partial playback result below the table. Keep a bootable control and independent recovery. Compare one change at a time. On failure stop, revert that change and retest the control.

| Area | How to test |
| --- | --- |
| Before boot | Inspect the generated configuration, `7.3.11-krjy` module directory, Image, DTB and initrd. Confirm the loader passes that DTB. Check UFS, QMP PHY, root filesystem, GPU firmware and any unlock drivers. Do not boot with missing files. |
| First boot | Check the live device tree, intended root mount and storage errors. Test backlight, display modes, touch corners, gestures, rotation and pen separately. Verify the GPU renderer is not software. |
| Qualcomm and radio | Check remote processor state, service logs and restart counts. Test cold boot, Wi-Fi traffic and reconnection after five warm reboots. Compare the shutdown workaround only with recovery available. Stop on the first hang. Remove workarounds once repeated tests pass without them. Test Bluetooth pairing and coexistence separately. |
| Audio | Verify UCM selection, amplifier protection and calibration first. Do not run a second mixer script or raise gain. With approval, start muted, test briefly at low volume, then check capture and resume separately. Mute and stop on pops, distortion or heat. |
| Power and time | Compare unplugged and plugged readings, battery trends and temperature, not just the icon. Stop on overheating. Check the clock before network sync, suspend drain, power key, cover wake and Wi-Fi after repeated resume. |
| Other devices | Test USB host and power roles, keyboard, sensors, cameras and hardware codecs individually. A device node is not proof of function. |

Record pins, hardware variant, test count, symptoms and rollback outcome. Keep evaluation, build, boot and individual runtime results separate. Redact private paths, identifiers and network details.

### Playback fallback on hardware (2026-12-31)

**Profile enumeration and automatic selection passed; audible playback was not tested.** One nabu on generation 40 used `1ec7388` with only the three playback-fallback UCM files overlaid. Capture timing was unchanged. Neither the profile nor the default device was forced.

- PipeWire 1.6.12 listed `HiFi-Playback` (priority 100) but not duplex `HiFi`. WirePlumber 0.5.21 automatically selected the fallback. The hardware default first appeared at about 2.08 s and remained the same for 25 consecutive samples in the 27 s observation.
- `alsa_output.platform-sound.HiFi-Playback__Speaker__sink` was a suspended stereo `api.alsa.pcm.sink` on `hw:X5,0`. All mixer snapshots matched the initial state. No new Q6AFE, SLIMBUS TX or amplifier errors were observed.
- Removing the temporary overlay restored `off` and `auto_null`. Nothing was deployed. No playback or recording stream ran; sound quality, all four speakers and microphone capture remain unverified.

## Microphone and SLPI

On one device with PipeWire 1.6.12, a failed capture probe removed the entire duplex `HiFi` profile. The offline test checks mappings, not ACP probing or WirePlumber selection.

- **Playback first:** with host approval, verify `HiFi-Playback` remains available when capture fails. Check the active profile and a real speaker sink, not `auto_null`. A saved choice (including `off`) or host policy may override priority. With both profiles available, check that ACP ranks `HiFi` higher. Do not infer audible output from enumeration.
- **Microphone:** check the card long name `Xiaomi-Pad5-nabu-K82`, MultiMedia1 playback and MultiMedia2 capture before opting in. A host rule disabling UCM or forcing a playback PCM can hide capture. With permission, check both channels, rule out silence and output loopback, and confirm the SLIMBUS TX route closes when the Mic device is disabled. Recheck playback and resume. If either fails, remove the profile and restore the prior host rules.
- **SLPI:** the importer checks only the ELF32 little-endian prefix, not image completeness, signatures or board compatibility. Do not rename split images. Before any deployment, review the matching Hexagon filesystem, device-specific calibration, registry access and FastRPC/SSC services. Do not copy another device’s calibration. In a separately approved test boot, check for stable SLPI operation without crashes or radio regressions before testing physical sensor changes, resume and idle drain. Revert to the previous boot entry on failure.

## Check the UPower battery state

The [7.3.11 gauge](https://github.com/Kumar-Jy/linux/blob/578ad5fa057514e2f464c365b524a9489f522624/drivers/power/supply/qcom_bms/qcom_fg.c#L1152-L1153) already reports positive current for charging. Keep UPower’s negative-current check. It does not control the charger.

While below full charge, compare the internal battery’s `status`, `current_now` (µA) and `capacity` under `/sys/class/power_supply/` with the corresponding device in `upower -d`. Repeat before connection, after the current settles and after unplugging. Check the capacity trend over several minutes. A cable can supply less power than the tablet consumes. Revisit the workaround only if charging is confirmed but the current stays negative and UPower consistently reports discharge.
