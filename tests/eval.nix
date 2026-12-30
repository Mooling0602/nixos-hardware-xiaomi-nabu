let
  nixpkgs = fetchTarball {
    url = "https://releases.nixos.org/nixos/unstable/nixos-27.05pre1153835.c4761e97a7a1/nixexprs.tar.zst";
    sha256 = "sha256-R8a1KR9nCLLKNBob20JM3KihzL5r6rT0UgBOqxfIKhw=";
  };
  baseline = import ../provider.nix;
  evaluate = import (nixpkgs + "/nixos/lib/eval-config.nix");
  system = evaluate {
    system = null;
    modules = [
      ../baseline.nix
      {
        system.stateVersion = "26.11";
        boot.loader.systemd-boot.enable = true;
        fileSystems."/" = {
          device = "/dev/disk/by-label/evaluation-only";
          fsType = "ext4";
        };
      }
    ];
  };
  # Exercise the portable entry without the pinned device packages.
  custom =
    (evaluate {
      system = null;
      modules = [
        ../default.nix
        {
          system.stateVersion = "26.11";
          hardware.graphics.enable = false;
          hardware.wirelessRegulatoryDatabase = false;
          hardware.deviceTree.name = "custom.dtb";
          boot.initrd.kernelModules = [ "custom" ];
          boot.initrd.extraFirmwarePaths = [ "custom.bin" ];
          hardware.xiaomi-nabu.remoteproc.enable = true;
          hardware.xiaomi-nabu.wifiShutdown.enable = true;
        }
      ];
    }).config;
  inherit (custom.systemd.services) rmtfs tqftpserv nabu-wifi-shutdown;
  inherit (system) config pkgs;
  inherit (config.boot) initrd;
  inherit (config.hardware) deviceTree;
  inherit (config.boot.kernelPackages) kernel;
  platform = pkgs.stdenv.hostPlatform.system;
  contains = xs: builtins.all (x: builtins.elem x xs);
  # Check the actual merged inputs before the NixOS firmware buildEnv.
  outputs = map (pkg: pkg.outPath);
  firmwareInputs = outputs (builtins.concatLists system.options.hardware.firmware.definitions);
in
assert !custom.hardware.graphics.enable && !custom.hardware.wirelessRegulatoryDatabase;
assert custom.hardware.deviceTree.name == "custom.dtb";
assert custom.boot.initrd.includeDefaultModules;
assert contains custom.boot.initrd.kernelModules [
  "custom"
  "ufs_qcom"
  "ufshcd_pltfrm"
];
assert contains custom.boot.initrd.extraFirmwarePaths [
  "custom.bin"
  "qcom/a630_sqe.fw"
];
assert rmtfs.unitConfig.ConditionPathExists == "/dev/qcom_rmtfs_mem1";
assert rmtfs.serviceConfig.ExecStart == "${pkgs.rmtfs}/bin/rmtfs -r -P -s";
assert tqftpserv.serviceConfig.ExecStart == "${pkgs.tqftpserv}/bin/tqftpserv";
assert nabu-wifi-shutdown.wantedBy == [ "shutdown.target" ];
assert nabu-wifi-shutdown.unitConfig.RefuseManualStart;
assert !nabu-wifi-shutdown.unitConfig.DefaultDependencies;
assert nabu-wifi-shutdown.unitConfig.ConditionPathExists == "/sys/module/ath10k_snoc";
assert !(nabu-wifi-shutdown.serviceConfig ? ExecStop);
assert
  nabu-wifi-shutdown.serviceConfig.ExecStart == "${pkgs.kmod}/bin/rmmod ath10k_snoc ath10k_core";
assert platform == "aarch64-linux";
assert config.hardware.graphics.enable && config.hardware.wirelessRegulatoryDatabase;
assert !config.hardware.xiaomi-nabu.remoteproc.enable;
assert !config.hardware.xiaomi-nabu.wifiShutdown.enable;
assert !(config.systemd.services ? rmtfs);
assert !(config.systemd.services ? tqftpserv);
assert !(config.systemd.services ? nabu-wifi-shutdown);
assert kernel.version == "6.17.0-sm8150" && kernel.modDirVersion == "6.17.0";
assert kernel.outPath == baseline.boot.kernelPackages.kernel.outPath;
assert deviceTree.enable && deviceTree.name == "qcom/sm8150-xiaomi-nabu.dtb";
assert deviceTree.package == "${kernel}/dtbs";
assert config.boot.loader.systemd-boot.installDeviceTree;
assert contains initrd.kernelModules [
  "ufs_qcom"
  "ufshcd_pltfrm"
];
assert contains initrd.availableKernelModules [
  "panel_novatek_nt36523"
  "ktz8866"
];
assert contains initrd.extraFirmwarePaths [
  "qcom/a630_sqe.fw"
  "qcom/a640_gmu.bin"
  "qcom/sm8150/xiaomi/nabu/a640_zap.mbn"
];
assert contains firmwareInputs (outputs (baseline.hardware.firmware ++ [ pkgs.wireless-regdb ]));
{
  inherit platform firmwareInputs;
  optionalUnits = map (name: custom.systemd.units."${name}.service".unit.drvPath) [
    "rmtfs"
    "tqftpserv"
    "nabu-wifi-shutdown"
  ];
  modules = kernel.modules.outPath;
  inherit (kernel) modDirVersion;
  kernel = kernel.outPath;
  dtb = "${deviceTree.package}/${deviceTree.name}";
  inherit (initrd) kernelModules availableKernelModules extraFirmwarePaths;
  firmware = config.hardware.firmware.outPath;
  initrd = config.system.build.initialRamdisk.drvPath;
  toplevel = config.system.build.toplevel.drvPath;
}
