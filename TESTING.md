# Validation and rollback

[简体中文](TESTING.zh.md) · [Setup](README.md)

## Offline checks

Run from the checkout with `nix-command`, flakes, nixfmt and the nixpkgs snapshot from [the test host](tests/eval.nix) cached. No command below installs or activates a system.

```sh
nixfmt --check *.nix modules/*.nix tests/*.nix
for f in *.nix modules/*.nix tests/*.nix; do nix-instantiate --parse "$f" >/dev/null || exit 1; done
nix flake check --offline --no-build --no-write-lock-file "path:$PWD"
nix eval --offline --option allow-import-from-derivation false --json --file tests/eval.nix --apply 'test: test {}'
```

These check module exports, defaults, requested kernel settings, overrides and [optional services](tests/features.nix). The feature tests use a substitute kernel and an empty UCM package. The test root is fictional. Do not deploy it.

With a cached [kernel source](kernel.nix) and real firmware packages, the test accepts `{ full = true; firmware = [ … ]; }` instead of `{}` to evaluate the kernel, initrd, system derivations and boot loader DTB path. A first fetch can be large. Full evaluation is not a build.

## Kernel-only builds and Cachix

Run this Bash example from the checkout on native `aarch64-linux`, for example a [GitHub Actions runner](https://docs.github.com/en/actions/reference/runners/github-hosted-runners) labeled `ubuntu-24.04-arm` with Nix installed and `nix-command` enabled. Check free space first. The build may exceed the runner’s disk or [time limit](https://docs.github.com/en/actions/reference/limits). It does not build an initrd or push anything.

```bash
set -euo pipefail
outputs=$(nix build --no-link --print-out-paths -f tests/eval.nix --arg kernelOnly true out modules)
mapfile -t paths <<< "$outputs"
[[ ${#paths[@]} == 2 ]]
closure=$(nix-store -qR "${paths[@]}" | sort -u)
printf '%s\n' "$closure"
[[ "$closure" == "$(sort -u <<< "$outputs")" ]]
```

`kernelOnly` selects the kernel and modules from [the test host](tests/eval.nix) instead of the system report. Only the output selectors were verified offline, not a full build or its closure.

The check stops on extra dependencies. Also inspect the final kernel configuration (`CONFIG_EXTRA_FIRMWARE`) and the output contents for embedded blobs. Follow the [source and license requirements](THIRD_PARTY.md). Keep firmware and initrd assembly local. The host must request the same store paths for cache hits: match nixpkgs, patches, configuration and overlays, not just the kernel version.

For an approved release only, use `printf '%s\n' "$outputs" | cachix push "$CACHE_NAME"` with those verified paths. [Cachix pushes dependencies too](https://docs.cachix.org/pushing). Avoid store-wide watching and [automatic pushes](https://docs.cachix.org/continuous-integration-setup/github-actions); give a cache-scoped write token only to a trusted, protected publishing step, never to pull requests. Configure the cache URL and trusted public key on the consuming host, not in this module.

## Device acceptance

No row below has passed on this branch. Keep a bootable control and independent recovery. Compare one change at a time. On failure stop, revert that change and retest the control.

| Area | How to test |
| --- | --- |
| Before boot | Inspect the generated configuration, `7.3.11-krjy` module directory, Image, DTB and initrd. Confirm the loader passes that DTB. Check UFS, QMP PHY, root filesystem, GPU firmware and any unlock drivers. Do not boot with missing files. |
| First boot | Check the live device tree, intended root mount and storage errors. Test backlight, display modes, touch corners, gestures, rotation and pen separately. Verify the GPU renderer is not software. |
| Qualcomm and radio | Check remote processor state, service logs and restart counts. Test cold boot, Wi-Fi traffic and reconnection after five warm reboots. Compare the shutdown workaround only with recovery available. Stop on the first hang. Remove workarounds once repeated tests pass without them. Test Bluetooth pairing and coexistence separately. |
| Audio | Verify UCM selection, amplifier protection and calibration first. Do not run a second mixer script or raise gain. With approval, start muted, test briefly at low volume, then check capture and resume separately. Mute and stop on pops, distortion or heat. |
| Power and time | Compare unplugged and plugged readings, battery trends and temperature, not just the icon. Stop on overheating. Check the clock before network sync, suspend drain, power key, cover wake and Wi-Fi after repeated resume. |
| Other devices | Test USB host and power roles, keyboard, sensors, cameras and hardware codecs individually. A device node is not proof of function. |

Record pins, hardware variant, test count, symptoms and rollback outcome. Keep evaluation, build, boot and individual runtime results separate. Redact private paths, identifiers and network details.

## Check the UPower battery state

The [7.3.11 gauge](https://github.com/Kumar-Jy/linux/blob/578ad5fa057514e2f464c365b524a9489f522624/drivers/power/supply/qcom_bms/qcom_fg.c#L1152-L1153) already reports positive current for charging. Keep UPower’s negative-current check. It does not control the charger.

While below full charge, compare the internal battery’s `status`, `current_now` (µA) and `capacity` under `/sys/class/power_supply/` with the corresponding device in `upower -d`. Repeat before connection, after the current settles and after unplugging. Check the capacity trend over several minutes. A cable can supply less power than the tablet consumes. Revisit the workaround only if charging is confirmed but the current stays negative and UPower consistently reports discharge.
