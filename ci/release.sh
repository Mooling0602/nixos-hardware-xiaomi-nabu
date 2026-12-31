#!/usr/bin/env bash
set -euo pipefail

die() { echo "error: $*" >&2; exit 1; }

audit() {
  local image=$1 modules=$2 source=$3 release=$4 revision=$5
  local expected actual file root driver
  expected=$(printf '%s\n' "$image" "$modules" | sort)
  actual=$(nix-store -qR "$image" "$modules" | sort -u)
  [[ $image != "$modules" && $actual == "$expected" ]] || die "unexpected kernel closure: $actual"
  actual=$(nix-store -qR "$source")
  [[ $actual == "$source" ]] || die "unexpected source closure: $actual"

  for file in "$image/Image" "$image/dtbs/qcom/sm8150-xiaomi-nabu.dtb" \
    "$source"/{.config,COPYING,LICENSES/preferred/GPL-2.0,recipe/kernel.nix,patches/series}; do
    [[ -s $file ]] || die "missing $file"
  done
  [[ $(<"$source/linux-revision") == "$revision" ]] || die "wrong kernel source"
  while IFS= read -r file; do
    [[ -s $source/patches/$file ]] || die "missing kernel patch $file"
  done < "$source/patches/series"
  local sdam=qcom-spmi-sdam-size.patch
  grep -Fxq "$sdam" "$source/patches/series" || die "missing SDAM patch in series"
  cmp "$source/patches/$sdam" "$source/recipe/patches/$sdam" || die "SDAM recipe patch mismatch"
  for root in "$image" "$modules"; do
    cmp "$source/COPYING" "$root/share/licenses/linux-nabu/COPYING"
    cmp "$source/LICENSES/preferred/GPL-2.0" "$root/share/licenses/linux-nabu/LICENSES/preferred/GPL-2.0"
    [[ ! -e $root/lib/firmware ]] || die "unexpected firmware directory"
  done
  # Reject nonempty settings, including a built-in initramfs that could carry blobs.
  awk -F= '/^CONFIG_(EXTRA_FIRMWARE|INITRAMFS_SOURCE)=/ && $2 != "\"\"" { exit 1 }' \
    "$source/.config" || die "embedded firmware or initramfs"
  grep -Fxq CONFIG_ARM64=y "$source/.config" || die "not an arm64 kernel"
  grep -Fxq CONFIG_CRYPTO_MD5=y "$source/.config" || die "iwd requires CONFIG_CRYPTO_MD5=y"
  local tree="$modules/lib/modules/$release"
  local -a files
  shopt -s globstar nullglob
  for driver in nt36523_ts spi-geni-qcom ath10k_snoc; do
    files=("$tree"/**/"$driver".ko{,.xz,.gz,.zst})
    [[ ${#files[@]} == 1 && -s ${files[0]} ]] || die "missing or ambiguous $driver module"
  done
  zstd -qt "$source/linux.tar.zst" "$source/nixpkgs.tar.zst"
}

pin() {
  local name=$1 path=$2
  cachix pin "$cache" "$name" "$path" --keep-revisions 1
  cachix pins get "$cache" "$name" --json | jq -e --arg path "$path" '
    .lastRevision.storePath == $path and .lastRevision.orphaned == false and
    .keep.tag == "Revisions" and .keep.contents == 1
  ' >/dev/null
  nix store verify --store "https://$cache.cachix.org" --option trusted-public-keys "$key" --sigs-needed 1 "$path"
  printf 'Verified pin %s: %s\n' "$name" "$path" >> "$GITHUB_STEP_SUMMARY"
}

publish() {
  local image=$1 modules=$2 source=$3
  local cache=xiaomi-nabu hash=${1##*/}
  local key='xiaomi-nabu.cachix.org-1:66LXnj7giR9gWfY0T6RXw2ijLx9ebTMsPdxvdD9A5cQ='
  [[ -n ${CACHIX_AUTH_TOKEN:-} ]] || die "missing cache write token"
  curl -fsS "https://app.cachix.org/api/v1/cache/$cache" | jq -e --arg key "$key" '
    .isPublic and (.publicSigningKeys | index($key) != null)
  ' >/dev/null || die "cache is not public or signing key changed"
  local head
  head=$(git ls-remote --exit-code origin refs/heads/main | cut -f1)
  [[ $head == "$GITHUB_SHA" ]] || die "main moved"
  # A rolling kernel pin must not strand older binaries without source.
  cachix push "$cache" "$source"
  pin "nabu-source-${hash%%-*}" "$source"
  cachix push "$cache" "$image" "$modules"
  pin nabu-aarch64-linux-kernel "$image"
  pin nabu-aarch64-linux-modules "$modules"
}

main() {
  local image modules source release revision size budget=${NABU_MAX_MIB:-700}
  image=$(nix eval --raw .#kernel.outPath)
  modules=$(nix eval --raw .#kernel.modules.outPath)
  source=$(nix eval --raw .#kernel-source.outPath)
  release=$(nix eval --raw .#kernel.modDirVersion)
  revision=$(nix eval --raw .#kernel.nabuRevision)
  audit "$image" "$modules" "$source" "$release" "$revision"
  nix path-info -Sh "$source" "$image" "$modules" | tee -a "$GITHUB_STEP_SUMMARY"
  size=$(nix path-info --json "$source" "$image" "$modules" | jq -er '[.[].narSize] | add')
  printf 'Total before compression: %s bytes; publication budget: %s MiB.\n' "$size" "$budget" >> "$GITHUB_STEP_SUMMARY"
  case $1 in
    check) return ;;
    publish)
      [[ $budget =~ ^[1-9][0-9]{0,4}$ ]] || die "invalid release budget"
      (( size <= budget * 1048576 )) || die "release budget exceeded"
      publish "$image" "$modules" "$source" ;;
    *) die "expected check or publish" ;;
  esac
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then main "$@"; fi
