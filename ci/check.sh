#!/usr/bin/env bash
set -euo pipefail

nixfmt --check ./*.nix ci/*.nix modules/*.nix tests/*.nix
for file in *.nix ci/*.nix modules/*.nix tests/*.nix; do
  nix-instantiate --parse "$file" >/dev/null
done
actionlint .github/workflows/kernel.yml
shellcheck ci/*.sh tests/*.sh modules/*.sh
bash tests/release.sh
bash tests/optional.sh

# A full flake check also realizes the Git source on native ARM.
nix eval --option allow-import-from-derivation false --json --file tests/eval.nix --apply 'test: test {}'
nix eval --json "path:$PWD#nixosModules" --apply 'modules: assert modules.default == modules.xiaomi-pad-5; true'
nix eval --json "path:$PWD#packages.aarch64-linux" --apply 'p: let k = p.kernel; in
  assert k.system == "aarch64-linux" && k.modDirVersion == "7.4.0-krjy";
  assert k.withRust && p.kernel-source.name == "linux-nabu-7.4.0-source";
  assert k.out.outputName == "out" && k.modules.outputName == "modules";
  k.nabuRevision'
