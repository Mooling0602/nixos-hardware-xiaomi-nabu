{
  lib,
  runCommand,
  zstd,
  kernel,
  nixpkgs,
}:
let
  # Include only public build inputs, never the whole working directory.
  recipe = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ../LICENSE
      ../THIRD_PARTY.md
      ../flake.nix
      ../kernel.nix
      ../nixpkgs.nix
      ../patches/qcom-spmi-sdam-size.patch
      ./source.nix
      ./source.sh
    ];
  };
in
runCommand "linux-nabu-${kernel.version}-source"
  {
    nativeBuildInputs = [ zstd ];
    allowedReferences = [ ];
    inherit recipe nixpkgs;
    linux = kernel.src;
    revision = kernel.nabuRevision;
    configFile = "${kernel.dev}/lib/modules/${kernel.modDirVersion}/build/.config";
  }
  ''
    bash ${./source.sh} ${lib.escapeShellArgs kernel.patches}
  ''
