#!/usr/bin/env bash
set -euo pipefail
image=${1:?expected a complete nabu SLPI image}
out=${2:?expected an output directory}

# Reject obvious input mistakes, not a substitute for PAS authentication.
if [[ ! -f $image || ! -s $image ]] || ! printf '\177ELF\001\001' | cmp -s -n 6 - "$image"; then
  echo "nabu: expected an uncompressed little-endian ELF32 SLPI image" >&2
  exit 1
fi
install -Dm444 "$image" "$out/lib/firmware/qcom/sm8150/xiaomi/nabu/slpi_nb.mbn"
