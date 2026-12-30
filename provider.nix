# Pinned comparison packages, independent of the upstream host modules.
let
  source = fetchTarball {
    url = "https://github.com/Mooling0602/nabu-nixos-wm/archive/f1e7199f9faad625d4ffa7af666b149f6154d621.tar.gz";
    sha256 = "sha256-i33uamM76Sg1BOfj/EWLi3YFjNLMlkQ4An2dvxedEOo=";
  };
  nodes = (builtins.fromJSON (builtins.readFile (source + "/flake.lock"))).nodes;
  pin = nodes.${nodes.root.inputs.nixpkgs}.locked;
  deviceNixpkgs = fetchTarball {
    url = "https://github.com/${pin.owner}/${pin.repo}/archive/${pin.rev}.tar.gz";
    sha256 = pin.narHash;
  };
  device = import deviceNixpkgs {
    system = "aarch64-linux";
    config = { };
    overlays = [ (import (source + "/pkgs")) ];
  };
in
{
  boot.kernelPackages = device.linuxKernel.packagesFor device.kernel-sm8150;
  hardware.firmware = [
    device.linux-firmware
    device.xiaomi-nabu-firmware
  ];

  # This trimmed 6.17 kernel lacks several default PC and TPM drivers.
  boot.initrd.includeDefaultModules = false;
  boot.initrd.systemd.tpm2.enable = false;
  systemd.tpm2.enable = false;
}
