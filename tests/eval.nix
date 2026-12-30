{
  nixpkgs ? fetchTarball {
    url = "https://releases.nixos.org/nixos/unstable/nixos-27.05pre1153835.c4761e97a7a1/nixexprs.tar.zst";
    sha256 = "sha256-R8a1KR9nCLLKNBob20JM3KihzL5r6rT0UgBOqxfIKhw=";
  },
  full ? false,
  kernelOnly ? false,
  firmware ? [ ],
}:
let
  system = import (nixpkgs + "/nixos/lib/eval-config.nix") {
    system = null;
    modules = [
      ../default.nix
      host
    ];
  };
  host = {
    system.stateVersion = "26.11";
    # Synthetic host: exercise systemd-boot without installing anything.
    boot.loader.systemd-boot = {
      enable = true;
      installDeviceTree = true;
    };
    fileSystems."/" = {
      device = "/dev/disk/by-label/nabu-test";
      fsType = "ext4";
    };
    hardware.firmware = firmware;
  };
  inherit (system) config;
  inherit (config.boot.kernelPackages) kernel;
  inherit (config.hardware) deviceTree;
  inherit (config.boot.initrd) extraFirmwarePaths;
  settings = kernel.configfile.structuredConfig;
in
assert system.pkgs.stdenv.hostPlatform.system == "aarch64-linux";
assert config.boot.loader.systemd-boot.installDeviceTree;
assert kernel.version == "7.3.11";
assert kernel.modDirVersion == "7.3.11-krjy";
assert kernel.nabuRevision == "578ad5fa057514e2f464c365b524a9489f522624";
assert kernel.buildDTBs && kernel.target == "Image";
assert deviceTree.enable && deviceTree.name == "qcom/sm8150-xiaomi-nabu.dtb";
assert !config.boot.initrd.includeDefaultModules;
assert config.hardware.graphics.enable && config.hardware.wirelessRegulatoryDatabase;
assert !(config.systemd.services ? rmtfs || config.systemd.services ? tqftpserv);
assert !(config.systemd.services ? nabu-wifi-shutdown);
assert config.hardware.xiaomi-nabu.audio.ucmPackage == null;
assert !(builtins.elem "novatek/novatek_nt36523_fw.bin" extraFirmwarePaths);
assert !(builtins.elem "nt36523_ts" config.boot.initrd.availableKernelModules);
assert builtins.all (name: builtins.elem name extraFirmwarePaths) [
  "qcom/a630_sqe.fw"
  "qcom/a640_gmu.bin"
  "qcom/sm8150/xiaomi/nabu/a640_zap.mbn"
];
assert builtins.all (name: settings.${name}.tristate == "y") [
  "EFI_STUB"
  "RD_ZSTD"
  "SCSI_UFS_QCOM"
  "PHY_QCOM_QMP_UFS"
  "DRM_MSM"
  "DRM_PANEL_NOVATEK_NT36523"
  "BACKLIGHT_KTZ8866"
];
assert settings.TOUCHSCREEN_NT36523_SPI.tristate == "m";
assert settings.EXT2_FS.tristate == "m";
assert settings.TCG_TIS.tristate == "m" && settings.TCG_CRB.tristate == "m";
assert settings.ATH10K_SNOC.tristate == "m" && settings.BT_HCIUART_QCA.tristate == "y";
assert settings.QCOM_PD_MAPPER.tristate == "y" && settings.QCOM_RMTFS_MEM.tristate == "y";
assert settings.SND_SOC_SM8150.tristate == "m" && settings.SND_SOC_CS35L41_I2C.tristate == "m";
assert import ./features.nix { inherit nixpkgs; };
if kernelOnly then
  { inherit (kernel) out modules; }
else
  {
    inherit (kernel) version modDirVersion nabuRevision;
    graphics = config.hardware.graphics.enable;
    inherit (deviceTree) name;
    inherit (config.boot.initrd) availableKernelModules;
    inherit extraFirmwarePaths;
  }
  // system.pkgs.lib.optionalAttrs full {
    kernelDrv = kernel.drvPath;
    initrdDrv = config.system.build.initialRamdisk.drvPath;
    systemDrv = config.system.build.toplevel.drvPath;
    dtb = config.boot.bootspec.extensions."org.nixos.systemd-boot".devicetree;
  }
