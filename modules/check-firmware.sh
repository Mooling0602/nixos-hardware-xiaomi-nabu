#!/usr/bin/env bash
set -euo pipefail
root=${1:?expected a firmware directory}
shift
if (( $# == 0 )); then
  echo "Expected at least one required firmware path" >&2
  exit 2
fi
missing=0
for file in "$@"; do
  if [[ ! -s $root/$file && ! -s $root/$file.zst ]]; then
    echo "nabu: missing or empty $file (raw or .zst) in hardware.firmware" >&2
    missing=1
  fi
done
exit "$missing"
