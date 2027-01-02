#!/usr/bin/env bash
set -euo pipefail
image=${1:?expected a Venus firmware path}
digest=${2:?expected an uncompressed SHA-256 digest}

# request_firmware tries the raw name first. Never let a compressed copy
# hide a wrong or empty raw image.
if [[ ! -e $image && -f $image.zst ]]; then
  tmp=$(mktemp)
  trap 'rm -f -- "$tmp"' EXIT
  zstd -dc -- "$image.zst" > "$tmp"
  image=$tmp
fi
if [[ ! -f $image || ! -s $image ]]; then
  echo "nabu: missing or empty $1 (raw or .zst) in hardware.firmware" >&2
  exit 1
fi
actual=$(sha256sum < "$image")
if [[ ${actual%% *} != "$digest" ]]; then
  echo "nabu: unexpected uncompressed SHA-256 for $1; review the firmware source" >&2
  exit 1
fi
