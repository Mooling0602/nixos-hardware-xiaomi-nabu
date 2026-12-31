#!/usr/bin/env bash
# Exercise the optional packages without opening a real card or using firmware.
set -euo pipefail
tmp=$(mktemp -d)
trap 'rm -rf -- "${tmp:?}"' EXIT

# Use a private loader and replace only the card ID normally supplied by ALSA.
export ALSA_CONFIG_UCM2="$tmp" ALSA_CONFIG_PATH=/dev/null
printf '%s\n' 'Syntax 4' 'UseCasePath.test { Directory "conf.d/sm8150" File "Xiaomi-Pad5-nabu-K82.conf" }' > "$tmp/ucm.conf"
cp -r ucm2/conf.d "$tmp/"
mkdir -p "$tmp/Xiaomi/nabu"
jq -Rr 'split("${CardId}") | join("Fixture")' ucm2/Xiaomi/nabu/HiFi.conf > "$tmp/Xiaomi/nabu/HiFi.conf"
alsaucm -n open strict:nabu-offline dump json | jq -e '
  .Verbs.HiFi.Devices |
  .Speaker.Values.PlaybackPCM == "hw:Fixture,0" and
  .Mic.Values.CapturePCM == "hw:Fixture,1" and
  .Mic.Values.CaptureChannels == "2"
' >/dev/null

# The offline dump does not execute cset. Guard the capture-only control set.
awk -F "'" '
  /cset/ {
    if ($2 !~ /^(AMIC MUX[56]|ADC MUX[56]|CDC_IF TX[56] MUX|AIF1_CAP Mixer SLIM TX[56]|ADC[13] Volume|MultiMedia2 Mixer SLIMBUS_0_TX)$/) exit 1
    seen[$2]++
  }
  END {
    if (length(seen) != 11) exit 1
    for (control in seen) if (seen[control] != 2) exit 1
  }
' ucm2/Xiaomi/nabu/HiFi.conf

# The SLPI importer must not include files adjacent to the selected image.
mkdir "$tmp/private"
image="$tmp/private/slpi_nb.mbn"
touch "$image" "$tmp/private/other.bin"
for invalid in "$tmp/missing" "$tmp/private" "$image" "$tmp/ucm.conf"; do
  if bash modules/install-slpi.sh "$invalid" "$tmp/bad" 2>/dev/null; then
    echo "Accepted invalid SLPI input: $invalid" >&2
    exit 1
  fi
done
test ! -e "$tmp/bad"
printf '\177ELF\001\001fixture' > "$image"
bash modules/install-slpi.sh "$image" "$tmp/out"
cmp "$image" "$tmp/out/lib/firmware/qcom/sm8150/xiaomi/nabu/slpi_nb.mbn"
test ! -e "$tmp/out/lib/firmware/qcom/sm8150/xiaomi/nabu/other.bin"
