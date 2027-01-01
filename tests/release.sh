#!/usr/bin/env bash
# Exercise the release gates with tiny archives and no network access.
set -euo pipefail

# Pushes reaching check may opt out of the kernel job by scope.
expect_build() {
  local actual
  actual=$(jq -n --arg message "$2" '{head_commit: {message: $message}}' | jq -r -f ci/kernel-build.jq)
  if [[ $actual != "$1" ]]; then
    printf 'Unexpected kernel decision %s for %q\n' "$actual" "$2" >&2
    exit 1
  fi
}
expect_build false 'ci(no-build): adjust checks'
expect_build false 'feat(no-build): enable audio'
expect_build false 'FIX(NO-BUILD)!: change defaults'
expect_build false 'custom-type(no-build): custom scope'
expect_build true 'feat(audio): enable audio'
expect_build true 'fix(no-build-extra): update kernel'
expect_build true 'fix: mention ci(no-build): in text'
expect_build true $'build: update kernel\n\nci(no-build): in body only'
expect_build true ''

tmp=$(mktemp -d)
trap 'rm -rf -- "${tmp:?}"' EXIT
export tmp GITHUB_STEP_SUMMARY="$tmp/summary" GITHUB_SHA=test CACHIX_AUTH_TOKEN=fixture
export NABU_MAX_MIB=5
export image="$tmp/hash-linux" mods="$tmp/modules" src="$tmp/src"
export linux="$tmp/linux" configFile="$tmp/config" recipe="$tmp/recipe"
export nixpkgs="$tmp/nixpkgs" revision=fixture out="$src"
mkdir -p "$linux/LICENSES/preferred" "$recipe" "$nixpkgs" "$image/dtbs/qcom" "$mods/lib/modules/test/kernel"
printf '%s\n' CONFIG_ARM64=y CONFIG_CRYPTO_LIB_MD5=y CONFIG_CRYPTO_MD5=y \
  CONFIG_RUST=y CONFIG_ANDROID_BINDER_IPC_RUST=y \
  'CONFIG_EXTRA_FIRMWARE=""' 'CONFIG_INITRAMFS_SOURCE=""' > "$configFile"
for file in "$linux"/{COPYING,LICENSES/preferred/GPL-2.0} "$recipe/kernel.nix" "$tmp/example.patch" \
  "$image"/{Image,dtbs/qcom/sm8150-xiaomi-nabu.dtb} "$mods/lib/modules/test/kernel"/{nt36523_ts,spi-geni-qcom,ath10k_snoc,hci_uart,snd-soc-sm8150,fastrpc,qcom-iris,qcom-camss}.ko.zst; do
  echo test > "$file"
done
for root in "$image" "$mods"; do
  mkdir -p "$root/share/licenses/linux-nabu"
  cp -R "$linux"/{COPYING,LICENSES} "$root/share/licenses/linux-nabu/"
done
storePatch="$tmp/0123456789abcdfghijklmnpqrsvwxyz-randstruct-provide-seed-5.19.patch"
echo randstruct > "$storePatch"
bash ci/source.sh "$storePatch" "$tmp/example.patch"
printf '%s\n' randstruct-provide-seed-5.19.patch example.patch | cmp - "$src/patches/series"
cmp "$src/patches/randstruct-provide-seed-5.19.patch" "$storePatch"
cmp "$src/patches/example.patch" "$tmp/example.patch"
tar --zstd -tf "$src/linux.tar.zst" | grep -Fx ./COPYING

nix-store() {
  shift
  printf '%s\n' "$@"
  if [[ ${FAIL:-} == closure ]]; then echo firmware; fi
}
nix() {
  case "$*" in
    *kernel.outPath) echo "$tmp/hash-linux" ;;
    *kernel.modules.outPath) echo "$mods" ;;
    *kernel-source.outPath) echo "$src" ;;
    *kernel.modDirVersion) echo test ;;
    *kernel.nabuRevision) echo fixture ;;
    path-info\ --json*) echo '[{"narSize":2097152}]' ;;
    path-info*) : ;;
    store\ verify*) [[ ${FAIL:-} != signature ]] ;;
    *) return 1 ;;
  esac
}
git() {
  [[ $* == "ls-remote --exit-code origin refs/heads/7.4" ]] || return 1
  echo test
}
curl() { echo '{"isPublic":true,"publicSigningKeys":["xiaomi-nabu.cachix.org-1:66LXnj7giR9gWfY0T6RXw2ijLx9ebTMsPdxvdD9A5cQ="]}'; }
cachix() {
  echo "$*" >> "$tmp/log"
  case $1 in
    push) : ;;
    pin) echo "$4" > "$tmp/pin" ;;
    pins) jq -n --arg p "$(<"$tmp/pin")" '{lastRevision:{storePath:$p, orphaned:(env.FAIL=="pin")}, keep:{tag:"Revisions",contents:1}}' ;;
    *) return 1 ;;
  esac
}
export -f nix-store nix git curl cachix

reject() {
  : > "$tmp/log"
  if bash ci/release.sh publish > "$tmp/error" 2>&1; then echo "unexpected publication: $1" >&2; exit 1; fi
  grep -Fq "$1" "$tmp/error"
  [[ ! -s $tmp/log ]]
}

bash ci/release.sh check
[[ ! -e $tmp/log ]]
FAIL=closure reject "unexpected kernel closure"
GITHUB_SHA=stale reject "7.4 moved"
NABU_MAX_MIB=1 reject "budget exceeded"
CACHIX_AUTH_TOKEN="" reject "missing cache write token"
cp "$src/patches/series" "$tmp/series"
echo missing.patch >> "$src/patches/series"
reject "missing kernel patch missing.patch"
cp "$tmp/series" "$src/patches/series"
for option in RUST ANDROID_BINDER_IPC_RUST; do
  grep -vFx "CONFIG_$option=y" "$configFile" > "$src/.config"
  reject "missing CONFIG_$option=y"
done
cp "$configFile" "$src/.config"
driver="$mods/lib/modules/test/kernel/qcom-camss.ko.zst"
: > "$driver"
reject "missing or ambiguous qcom-camss module"
echo test > "$driver"
grep -vFx CONFIG_CRYPTO_MD5=y "$configFile" > "$src/.config"
reject "iwd requires CONFIG_CRYPTO_MD5=y"
echo CONFIG_CRYPTO_MD5=m >> "$src/.config"
reject "iwd requires CONFIG_CRYPTO_MD5=y"
cp "$configFile" "$src/.config"
echo 'CONFIG_EXTRA_FIRMWARE="blob"' >> "$src/.config"
reject "embedded firmware"
cp "$configFile" "$src/.config"
echo 'CONFIG_INITRAMFS_SOURCE="initrd"' >> "$src/.config"
reject "embedded firmware"
cp "$configFile" "$src/.config"
for reason in pin signature; do
  : > "$tmp/log"
  if FAIL=$reason bash ci/release.sh publish; then exit 1; fi
  grep -Fxq "push xiaomi-nabu $src" "$tmp/log"
  if grep -Fq "$image" "$tmp/log"; then exit 1; fi
done
: > "$tmp/log"
bash ci/release.sh publish
grep -Fxq "pin xiaomi-nabu nabu-source-hash $src --keep-revisions 1" "$tmp/log"
grep -Fxq "pin xiaomi-nabu nabu-7.4-aarch64-linux-kernel $image --keep-revisions 1" "$tmp/log"
grep -Fxq "pin xiaomi-nabu nabu-7.4-aarch64-linux-modules $mods --keep-revisions 1" "$tmp/log"
