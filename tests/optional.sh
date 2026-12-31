#!/usr/bin/env bash
# Parse the microphone profile without opening a real card.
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
