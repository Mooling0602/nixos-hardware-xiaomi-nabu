# Xiaomi Pad 5 (nabu). The host supplies a matching kernel and firmware.
{ lib, ... }:
{
  imports = [ ./services.nix ];

  nixpkgs.hostPlatform = lib.mkDefault "aarch64-linux";
  hardware.graphics.enable = lib.mkDefault true;
  hardware.wirelessRegulatoryDatabase = lib.mkDefault true;

  hardware.deviceTree = {
    enable = lib.mkDefault true;
    name = lib.mkDefault "qcom/sm8150-xiaomi-nabu.dtb";
  };

  boot.initrd = {
    # Built into the reference kernel. Keep early loading for modular UFS hosts.
    kernelModules = [
      "ufs_qcom"
      "ufshcd_pltfrm"
    ];

    # DRM/MSM is built in, but the panel and backlight drivers are modules.
    availableKernelModules = [
      "panel_novatek_nt36523"
      "ktz8866"
    ];

    # Collecting firmware from loadable modules alone misses built-in Adreno.
    extraFirmwarePaths = [
      "qcom/a630_sqe.fw"
      "qcom/a640_gmu.bin"
      "qcom/sm8150/xiaomi/nabu/a640_zap.mbn"
    ];
  };
}
