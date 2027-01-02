#!/usr/bin/env bash
# Exercise UCM and firmware checks without hardware or real firmware.
set -euo pipefail
tmp=$(mktemp -d)
trap 'rm -rf -- "${tmp:?}"' EXIT

# Use a private loader and replace only the card ID normally supplied by ALSA.
export ALSA_CONFIG_UCM2="$tmp" ALSA_CONFIG_PATH=/dev/null
printf '%s\n' 'Syntax 4' 'UseCasePath.test { Directory "conf.d/sm8150" File "Xiaomi-Pad5-nabu-K82.conf" }' > "$tmp/ucm.conf"
mkdir -p "$tmp/conf.d/sm8150"
cp ucm2/conf.d/sm8150/Xiaomi-Pad5-nabu-K82.conf "$tmp/conf.d/sm8150/"
mkdir -p "$tmp/Xiaomi/nabu"
# Compare every mixer command and its owning section, without executing it.
routes() {
  awk '
    /^[[:space:]]*#/ { next }
    $1 == "SectionVerb" || $1 == "SectionDevice.\"Mic\"" { section = $1 }
    /^}/ { section = "" }
    $1 ~ /Sequence$/ { print section, $1; sequence = 1; next }
    $1 == "]" { sequence = 0; next }
    sequence && NF {
      if ($1 != "cset") exit 1
      sub(/^[[:space:]]*cset[[:space:]]+/, "")
      print
    }
  ' "$1"
}
cat > "$tmp/expected" <<'EOF'
SectionVerb EnableSequence
"name='BR PCM Soft Ramp' 4ms"
"name='TR PCM Soft Ramp' 4ms"
"name='BL PCM Soft Ramp' 4ms"
"name='TL PCM Soft Ramp' 4ms"
"name='QUAT_TDM_RX_0 Audio Mixer MultiMedia1' 1"
"name='CDC_IF TX5 MUX' DEC5"
"name='CDC_IF TX6 MUX' DEC6"
"name='AIF1_CAP Mixer SLIM TX5' 1"
"name='AIF1_CAP Mixer SLIM TX6' 1"
"name='MultiMedia2 Mixer SLIMBUS_0_TX' 1"
SectionVerb DisableSequence
"name='MultiMedia2 Mixer SLIMBUS_0_TX' 0"
"name='AIF1_CAP Mixer SLIM TX5' 0"
"name='AIF1_CAP Mixer SLIM TX6' 0"
"name='CDC_IF TX5 MUX' ZERO"
"name='CDC_IF TX6 MUX' ZERO"
"name='QUAT_TDM_RX_0 Audio Mixer MultiMedia1' 0"
SectionDevice."Mic" EnableSequence
"name='AMIC MUX5' ADC3"
"name='AMIC MUX6' ADC1"
"name='ADC MUX5' AMIC"
"name='ADC MUX6' AMIC"
"name='ADC1 Volume' 1"
"name='ADC3 Volume' 1"
SectionDevice."Mic" DisableSequence
"name='ADC1 Volume' 0"
"name='ADC3 Volume' 0"
"name='AMIC MUX5' ZERO"
"name='AMIC MUX6' ZERO"
"name='ADC MUX5' DMIC"
"name='ADC MUX6' DMIC"
EOF

# Parse the actual package contents for both ownership modes, without a build.
nix eval --offline --impure --json --expr '
  let pkgs = import (import ./nixpkgs.nix) { config = {}; overlays = []; };
      profiles = manageSpeaker: (pkgs.callPackage ./ucm.nix { inherit manageSpeaker; }).profiles;
  in { host = profiles false; board = profiles true; }
' > "$tmp/packages.json"
for mode in host board; do
  while IFS= read -r name; do
    jq -jr --arg mode "$mode" --arg name "$name" '.[$mode][$name] | split("${CardId}") | join("Fixture")' \
      "$tmp/packages.json" > "$tmp/Xiaomi/nabu/$name"
  done < <(jq -r --arg mode "$mode" '.[$mode] | keys[]' "$tmp/packages.json")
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
  dir="$tmp/Xiaomi/nabu"
  routes "$dir/HiFi.conf" > "$tmp/duplex"
  routes "$dir/HiFi-Playback.conf" > "$tmp/playback"
  if [[ $mode == board ]]; then
    diff -u "$tmp/expected" "$tmp/duplex"
    awk '/^SectionDevice/ { exit } /SectionVerb|PCM Soft Ramp|QUAT_TDM_RX_0/' "$tmp/expected" | diff -u - "$tmp/playback"
    awk '/Sequence|cset|Capture/ { exit 1 }' "$dir/Speaker.conf"
  else
    awk '!/PCM Soft Ramp|QUAT_TDM_RX_0/' "$tmp/expected" | diff -u - "$tmp/duplex"
    test ! -s "$tmp/playback"
  fi
  awk '/Capture/ { exit 1 }' "$dir/HiFi-Playback.conf"
done
awk '/Sequence|cset|Capture/ { exit 1 }' ucm2/conf.d/sm8150/Xiaomi-Pad5-nabu-K82.conf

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

# Hash the selected image after decompression, not the archive or its name.
venus="$tmp/venus.mbn"
printf fixture > "$tmp/payload"
digest=$(sha256sum < "$tmp/payload")
check_venus() { bash modules/check-venus.sh "$venus" "${digest%% *}"; }
reject_venus() {
  if check_venus 2>/dev/null; then
    echo "Accepted missing, empty, corrupt or mismatched Venus firmware" >&2
    exit 1
  fi
}
reject_venus
printf corrupt > "$venus.zst"
reject_venus
printf wrong | zstd -qc > "$venus.zst"
reject_venus
zstd -qfc "$tmp/payload" > "$venus.zst"
check_venus
: > "$venus"
reject_venus
printf wrong > "$venus"
reject_venus
cp "$tmp/payload" "$venus"
check_venus
