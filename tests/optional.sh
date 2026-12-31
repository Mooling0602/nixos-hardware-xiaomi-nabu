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
for src in ucm2/Xiaomi/nabu/*.conf; do
  jq -Rr 'split("${CardId}") | join("Fixture")' "$src" > "$tmp/Xiaomi/nabu/${src##*/}"
done
alsaucm -n open strict:nabu-offline dump json | jq -e '
  .Verbs as $v |
  $v.HiFi.Devices as $both |
  $v["HiFi-Playback"].Devices as $play |
  ($play | keys) == ["Speaker"] and
  $play.Speaker == $both.Speaker and
  ($play.Speaker.Values | has("CapturePCM") | not) and
  $both.Speaker.Values.PlaybackPCM == "hw:Fixture,0" and
  $both.Speaker.Values.PlaybackChannels == "2" and
  $both.Mic.Values.CapturePCM == "hw:Fixture,1" and
  $both.Mic.Values.CaptureChannels == "2"
' >/dev/null

# Both verbs share this file. It must never acquire mixer actions.
if awk '/Sequence|cset|Capture/ { found = 1 } END { exit !found }' ucm2/Xiaomi/nabu/HiFi-Playback.conf; then
  echo "Playback must not depend on capture or change controls" >&2
  exit 1
fi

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
