{
  nixpkgs ? import ../nixpkgs.nix,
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
  pw = config.services.pipewire;
  audioEnv = config.systemd.user.services;
  rule = builtins.head pw.wireplumber.extraConfig."40-nabu"."monitor.alsa.rules";
  settings = kernel.configfile.structuredConfig;
in
assert system.pkgs.stdenv.hostPlatform.system == "aarch64-linux";
assert config.boot.loader.systemd-boot.installDeviceTree;
assert kernel.version == "7.4.0";
assert kernel.modDirVersion == "7.4.0-krjy";
assert kernel.nabuRevision == "429a668ef3e9f93d0f482ddc62ffb33f5b238635";
assert kernel.withRust;
assert builtins.all (p: baseNameOf (toString p) != "qcom-spmi-sdam-size.patch") kernel.patches;
assert kernel.buildDTBs && kernel.target == "Image";
assert deviceTree.enable && deviceTree.name == "qcom/sm8150-xiaomi-nabu.dtb";
assert !config.boot.initrd.includeDefaultModules;
assert config.hardware.graphics.enable && config.hardware.wirelessRegulatoryDatabase;
assert !config.hardware.xiaomi-nabu.iris.allowFirmwareBoot;
assert !config.hardware.xiaomi-nabu.iris.cachedCapture;
assert config.hardware.xiaomi-nabu.iris.firmwareSha256 == null;
assert !(config.environment.etc ? "modprobe.d/nabu-iris.conf");
assert !(system.pkgs.lib.hasInfix "qcom_iris" config.boot.extraModprobeConfig);
assert !(config.systemd.services ? rmtfs || config.systemd.services ? tqftpserv);
assert !(config.systemd.services ? nabu-wifi-shutdown);
assert
  config.hardware.xiaomi-nabu.audio.ucmPackage
  == system.pkgs.callPackage ../ucm.nix { manageSpeaker = true; };
assert pw.enable && pw.wireplumber.enable && pw.audio.enable && pw.alsa.enable && pw.pulse.enable;
assert builtins.any (
  c:
  (c.name or "") == "nabu-check-audio-firmware"
  && system.pkgs.lib.hasInfix "nabu/adsp.mbn" c.buildCommand
) config.system.checks;
assert
  audioEnv.pipewire.environment.ALSA_CONFIG_UCM2 == audioEnv.wireplumber.environment.ALSA_CONFIG_UCM2;
assert !(config.systemd.services.pipewire.environment ? ALSA_CONFIG_UCM2);
assert rule.matches == [ { "device.name" = "alsa_card.platform-sound"; } ];
assert rule.actions.update-props."device.routes.default-source-volume" == 1.0;
assert rule.actions.update-props."device.routes.default-sink-volume" == 0.015625;
assert !(builtins.elem "novatek/novatek_nt36523_fw.bin" extraFirmwarePaths);
assert !(builtins.elem "nt36523_ts" config.boot.initrd.availableKernelModules);
assert builtins.all (name: builtins.elem name extraFirmwarePaths) [
  "qcom/a630_sqe.fw"
  "qcom/a640_gmu.bin"
  "qcom/sm8150/xiaomi/nabu/a640_zap.mbn"
];
assert builtins.all (name: settings.${name}.tristate == "y") [
  "RUST"
  "ANDROID_BINDER_IPC_RUST"
  "EFI_STUB"
  "RD_ZSTD"
  "SCSI_UFS_QCOM"
  "PHY_QCOM_QMP_UFS"
  "DRM_MSM"
  "DRM_PANEL_NOVATEK_NT36523"
  "BACKLIGHT_KTZ8866"
  "CRYPTO_MD5"
];
assert settings.TOUCHSCREEN_NT36523_SPI.tristate == "m";
assert settings.EXT2_FS.tristate == "m";
assert settings.TCG_TIS.tristate == "m" && settings.TCG_CRB.tristate == "m";
assert settings.ATH10K_SNOC.tristate == "m" && settings.BT_HCIUART_QCA.tristate == "y";
assert settings.QCOM_PD_MAPPER.tristate == "y" && settings.QCOM_RMTFS_MEM.tristate == "y";
assert settings.SND_SOC_SM8150.tristate == "m" && settings.SND_SOC_CS35L41_I2C.tristate == "m";
assert builtins.all (name: settings.${name}.tristate == "m") [
  "QCOM_FASTRPC"
  "VIDEO_QCOM_IRIS"
  "VIDEO_QCOM_CAMSS"
];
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
