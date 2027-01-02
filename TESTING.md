# Validation and rollback

[简体中文](TESTING.zh.md) · [Setup](README.md)

## Offline checks

Run at the checkout root with Bash, `nix-command`, flakes, jq, zstd, nixfmt, ShellCheck, actionlint, alsaucm and the [pinned nixpkgs](nixpkgs.nix) cached. This does not build Linux or activate a system.

```sh
bash ci/check.sh
```

These check module exports, defaults, requested kernel settings, overrides and [optional services](tests/features.nix). Feature tests use a substitute kernel. [Package tests](tests/optional.sh) parse UCM endpoints with a virtual card and check SLPI installation and raw/compressed Venus digest handling with synthetic data, without audio streams or real firmware. The test root is fictional. Do not deploy it.

With a cached [kernel source](kernel.nix) and real firmware packages, the test accepts `{ full = true; firmware = [ … ]; }` instead of `{}` to evaluate the kernel, initrd, system derivations and boot loader DTB path. A first fetch can be large. Full evaluation is not a build.

## Kernel builds and Cachix

On pushes to the original repository’s `7.4`, the [workflow](.github/workflows/kernel.yml) uses the **last commit’s subject** to select jobs. Prefixes are case-insensitive.

- `docs` and `chore` skip all jobs, with or without a scope or `!` (e.g. `docs:`, `chore!:`, `docs(kernel)!:`). GitHub may still show a skipped run.
- For any other type, the exact `no-build` scope runs only `check` (e.g. `feat(no-build):`, `fix(no-build)!:`, `ci(no-build):`). Mentions in the description or body do not count.
- All other subjects run `check`, build on [native ARM64](https://docs.github.com/en/actions/reference/runners/github-hosted-runners) and publish to Cachix after the output audit and release checks pass.

Split mixed pushes or end with a full-build commit if earlier changes need a build. PRs targeting `7.4` always run only `check`. Manual runs ignore the subject and default to building without publishing.

`check` needs no cache token. [Release tests](tests/release.sh) use tiny fixtures and mocked uploads. Check disk space and [job limits](https://docs.github.com/en/actions/reference/limits). A full flake check may fetch Linux even with `--no-build`.

To reproduce a build without publishing, run on `aarch64-linux` from a clean checkout:

```bash
nix flake check --no-build --no-write-lock-file
nix build -L --no-link --print-out-paths '.#kernel^out,modules' .#kernel-source
GITHUB_STEP_SUMMARY=/dev/stdout bash ci/release.sh check
```

The [audit](ci/release.sh) checks Image, the board DTB, driver files, notices, final configuration and the exact runtime closures. Nonempty `CONFIG_EXTRA_FIRMWARE` or `CONFIG_INITRAMFS_SOURCE` blocks publication. This cannot establish licensing or detect arbitrary embedded bytes. Review source changes for blobs and [redistribution requirements](THIRD_PARTY.md). Never upload firmware, initrd, the development output or the system closure.

Check that the final configuration enables Rust and Rust Binder. The audit requires exactly one module each for touch, SPI, Wi-Fi, Bluetooth UART, SM8150 audio, FastRPC, Iris and CAMSS. Module presence does not prove hardware function.

### Maintainer procedure

1. Restrict the shared `cachix` environment to the exact branches `main` and `7.4`. Protect both branches and review workflow changes: both can access the same `CACHIX_AUTH_TOKEN` environment secret. Scope its write access to `xiaomi-nabu` alone.
2. Monitor account usage, including other caches and retained source pins. `NABU_MAX_MIB` limits a single publication to 700 MiB by default (total uncompressed NAR size), **not** the available storage.
3. The workflow checks the public key and current `7.4`, then pushes, pins and verifies source before binaries. It checks pin targets, signatures and remote contents. Updates are not atomic. On partial failure, inspect all three pins. To retry the current `7.4`, run **Nabu kernel** manually on `7.4` with `publish` enabled. Leave it unchecked for a build and audit without publication.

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

The [pins](https://docs.cachix.org/pins) `nabu-7.4-aarch64-linux-kernel` and `nabu-7.4-aarch64-linux-modules` protect only the newest 7.4 revision each, independently of the 7.3.11 pins. Older binaries can remain available after losing protection. Never expire a corresponding source pin while either binary is distributed. Keep a backup. [Garbage collection](https://docs.cachix.org/garbage-collection) runs across caches when the account reaches its storage limit, not when a pin advances. No pin is deleted automatically by this workflow.

## Device acceptance

Keep a tested 7.3.11 boot entry and independent recovery. Protect the previous system closure from garbage collection and retain its kernel, DTB and initrd on the boot partition. Review persistent timers before first boot: a clock far in the future can trigger early cleanup. Check RTC, system time and SDAM access errors before network time sync. On failure, stop testing, select the old system in the boot menu, check `uname -r` for `7.3.11-krjy` and restore the original host input. Do not blindly write to RTC or SDAM.

| Area | How to test |
| --- | --- |
| Before boot | Inspect the generated configuration, `7.4.0-krjy` module directory, Image, DTB and initrd. Confirm the loader passes that DTB. Check UFS, QMP PHY, root filesystem, GPU firmware and any unlock drivers. Do not boot with missing files. |
| First boot | Check the live device tree, intended root mount and storage errors. Test backlight, display modes, touch corners, gestures, rotation and pen separately. Verify the GPU renderer is not software. |
| Qualcomm and radio | Check remote processor state, service logs and restart counts. Test cold boot, Wi-Fi traffic and reconnection after five warm reboots. Compare the shutdown workaround only with recovery available. Stop on the first hang. Remove workarounds once repeated tests pass without them. Test Bluetooth pairing and coexistence separately. |
| Audio | Verify UCM selection, amplifier protection and calibration first. Do not run a second mixer script or raise gain. With approval, start muted, test briefly at low volume, then check capture and resume separately. Mute and stop on pops, distortion or heat. |
| Power and time | Compare unplugged and plugged readings, battery trends and temperature, not just the icon. Stop on overheating. Check the clock before network sync, suspend drain, power key, cover wake and Wi-Fi after repeated resume. |
| Video | Start with [Iris preflight](VIDEO.md). Do not open codec nodes without separate approval. |
| Other devices | Test USB host and power roles, keyboard, sensors, and cameras individually. A device node is not proof of function. |

Record the software versions, hardware variant, test conditions, expected behavior and observed results. Distinguish evaluation, build, boot and runtime tests. Omit local deployment numbers, private paths, identifiers and network details.

## Microphone and SLPI

### Audio support and test conditions

Built-in speaker playback and stereo microphone capture were verified on Xiaomi Pad 5 (`xiaomi,nabu`) after reboot with [the board UCM profile at `7eb57aa`](https://github.com/Mooling0602/nixos-hardware-xiaomi-nabu/commit/7eb57aa98beb52be928726626e468ac7265bab59), kernel `7.3.11-krjy`, PipeWire 1.6.12 and WirePlumber 0.5.21. These are tested versions, not minimum requirements. That test used host-managed speaker routing. It does not establish audible playback with the new defaults. This is not a 7.4 test result.

### Host integration checks

For a clean test, import the module with the required firmware and no UCM override, preset mixer state or separate speaker service. Cold boot and use a test account with no saved routes. Before playback, verify that the audio DSP is running and all four amplifiers are present, protected and calibrated. Otherwise do not play audio.

Use `wpctl status` to identify the card, hardware sink and microphone source. Use `pactl list cards` if the PulseAudio compatibility service is available. Check the active profile separately from the list of supported profiles. Saved choices can override automatic selection.

| Check | Expected result |
| --- | --- |
| Duplex audio | With no conflicting policy or saved profile, `HiFi` is selected after reboot. Both a speaker sink and a microphone source are present. A monitor of the output does not count as a microphone. |
| Playback | After checking amplifier protection and calibration, start muted and briefly play a quiet signal at low volume. Confirm audible sound without distortion. A running PCM alone is insufficient. |
| Capture | Mute the speakers. Record two channels at 48 kHz using the microphone source. Compare a quiet interval with a nearby sound in the same recording. Both channels should respond. This does not establish physical microphone placement or independence. |
| Playback fallback | Select `HiFi-Playback`. The hardware sink should remain available without a microphone source. If capture probing fails, check that this profile is still available and the only output is not `auto_null`. |
| Release | Stop clients and switch from `HiFi` to `off` or `HiFi-Playback` before stopping WirePlumber. Compare capture controls and PCM state with the idle baseline. Muting, suspending a node or stopping the service alone may leave routes active. |

### Troubleshooting and remaining checks

- **Missing duplex profile:** [ACP probes before enabling Mic](https://github.com/PipeWire/pipewire/blob/1.6.12/spa/plugins/alsa/acp/alsa-ucm.c#L2559-L2642). The [profile](ucm2/Xiaomi/nabu/HiFi.conf) selects DEC5/6, then AIF1 TX5/6, then `SLIMBUS_0_TX`. Connecting only the backend can allow PCM open but fail `PREPARE` with `EALREADY` (`-114`). Offline checks verify the mapping and order, not hardware operation.
- **Quiet input:** check mute, restored route levels and per-card defaults. [WirePlumber 0.5.21](https://gitlab.freedesktop.org/pipewire/wireplumber/-/blob/0.5.21/src/scripts/device/apply-routes.lua#L55-65) can use the card’s `device.routes.default-sink-volume` for input when neither `channelVolumes` nor `device.routes.default-source-volume` is set. Configure input and output independently on the host rather than raising ADC gain.
- **High-pass filter:** TX5/6 cutoffs may remain at 150 Hz after capture. The [codec driver](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/sound/soc/codecs/wcd934x.c#L5032-L5084) sets this value on power-up without saving the previous setting. Compare against the actual baseline, not a fixed reset value.
- **TX5 underflow:** [status `0x6`](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/sound/soc/codecs/wcd934x.c#L2277-L2310) indicates both underflow and port closure. Check timing against stream shutdown, frame counts and XRUNs before attributing sample loss. Stop testing on in-stream errors or repeated warnings.

Individual speaker operation, suspend/resume, idle power and long-term stability still need separate checks.

### SLPI

The importer checks only the ELF32 little-endian prefix, not image completeness, signatures or board compatibility. Do not rename split images. Before any deployment, review the matching Hexagon filesystem, device-specific calibration, registry access and FastRPC/SSC services. Do not copy another device’s calibration. In a separately approved test boot, check for stable SLPI operation without crashes or radio regressions before testing physical sensor changes, resume and idle drain. Revert to the previous boot entry on failure.

## Check the UPower battery state

The [7.4.0 gauge](https://github.com/Kumar-Jy/linux/blob/429a668ef3e9f93d0f482ddc62ffb33f5b238635/drivers/power/supply/qcom_bms/qcom_fg.c#L1152-L1153) already reports positive current for charging. Keep UPower’s negative-current check. It does not control the charger.

Compare USB-PD and conventional USB chargers against 7.3.11 at similar battery levels and loads. Record time to stable charging, battery current and temperature. Check screen-off operation, resume and charging near full capacity. The 3 A PMIC fast-charge limit and 5 s APSD retry window are not acceptance targets. If the tablet heats abnormally or charging repeatedly cuts out, unplug it, stop testing and roll back.

While below full charge, compare the internal battery’s `status`, `current_now` (µA) and `capacity` under `/sys/class/power_supply/` with the corresponding device in `upower -d`. Repeat before connection, after the current settles and after unplugging. Check the capacity trend over several minutes. A cable can supply less power than the tablet consumes. Revisit the workaround only if charging is confirmed but the current stays negative and UPower consistently reports discharge.
