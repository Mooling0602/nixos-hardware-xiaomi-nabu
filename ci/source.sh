#!/usr/bin/env bash
set -euo pipefail
: "${out:?}" "${recipe:?}" "${linux:?}" "${configFile:?}" "${revision:?}" "${nixpkgs:?}"

archive() {
  tar --sort=name --mtime=@1 --owner=0 --group=0 --numeric-owner -C "$1" -cf - . |
    zstd -q -T2 -o "$out/$2.tar.zst"
}

mkdir -p "$out/patches"
cp -R "$recipe" "$out/recipe"
cp -R "$linux/COPYING" "$linux/LICENSES" "$out/"
cp -L "$configFile" "$out/.config"
printf '%s\n' "$revision" > "$out/linux-revision"
: > "$out/patches/series"
for patch in "$@"; do
  name=$(basename "$patch")
  # A store hash in either the filename or series creates a Nix reference.
  if [[ $name =~ ^[0-9abcdfghijklmnpqrsvwxyz]{32}-(.+)$ ]]; then
    name=${BASH_REMATCH[1]}
  fi
  test ! -e "$out/patches/$name"
  cp -L "$patch" "$out/patches/$name"
  printf '%s\n' "$name" >> "$out/patches/series"
done

# Stream both trees; avoid a second uncompressed checkout on the runner.
archive "$linux" linux
archive "$nixpkgs" nixpkgs
