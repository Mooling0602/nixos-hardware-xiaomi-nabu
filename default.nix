{ lib, pkgs, ... }:
{
  imports = [
    ./modules/firmware.nix
    ./modules/iris.nix
    ./modules/qualcomm.nix
    ./modules/audio.nix
  ];

  nixpkgs.hostPlatform = lib.mkDefault "aarch64-linux";
  assertions = [
    {
      assertion = pkgs.stdenv.hostPlatform.system == "aarch64-linux";
      message = "The Xiaomi Pad 5 (nabu) profile requires aarch64-linux.";
    }
  ];

  boot.kernelPackages = lib.mkDefault (pkgs.linuxPackagesFor (pkgs.callPackage ./kernel.nix { }));

  hardware.graphics.enable = lib.mkDefault true;
  hardware.wirelessRegulatoryDatabase = lib.mkDefault true;

  hardware.deviceTree = {
    enable = lib.mkDefault true;
    name = lib.mkDefault "qcom/sm8150-xiaomi-nabu.dtb";
  };

  # The board defconfig does not provide the generic PC driver set.
  boot.initrd.includeDefaultModules = lib.mkDefault false;
}
