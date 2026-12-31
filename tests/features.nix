# Evaluate runtime integration independently from the device kernel fetch.
{ nixpkgs }:
let
  eval =
    extra:
    import (nixpkgs + "/nixos/lib/eval-config.nix") {
      system = null;
      modules = [
        ../default.nix
        ({ pkgs, ... }: {
          system.stateVersion = "26.11";
          boot.kernelPackages = pkgs.linuxPackages;
          hardware.deviceTree.name = "override.dtb";
          boot.initrd.includeDefaultModules = true;
          boot.initrd.availableKernelModules = [ "host_module" ];
          boot.initrd.extraFirmwarePaths = [ "host-test.bin" ];
          hardware.graphics.enable = false;
          hardware.wirelessRegulatoryDatabase = false;
        })
        extra
      ];
    };
  active = eval (
    { pkgs, ... }: {
      services.pipewire.enable = true;
      services.pipewire.wireplumber.enable = true;
      hardware.xiaomi-nabu = {
        earlyTouch.enable = true;
        remoteproc.enable = true;
        wifiShutdown.enable = true;
        audio.ucmPackage = pkgs.callPackage ../ucm.nix { };
      };
    }
  );
  inherit (active) pkgs config;
  inherit (config.systemd) services;
  inherit (config.boot) initrd;
  inherit (pkgs) lib;
  userEnv = config.systemd.user.services;
  path = userEnv.pipewire.environment.ALSA_CONFIG_UCM2;
  systemWide =
    (active.extendModules { modules = [ { services.pipewire.systemWide = true; } ]; }).config.systemd;
  disabled =
    extra:
    let
      c = (eval extra).config;
    in
    !(c.systemd.user.services ? pipewire.environment.ALSA_CONFIG_UCM2)
    && !(c.systemd.user.services ? wireplumber.environment.ALSA_CONFIG_UCM2)
    && !(c.services.pipewire.wireplumber.extraConfig ? "40-nabu")
    && !c.services.pipewire.alsa.enable
    && !c.services.pipewire.pulse.enable;
  optOut = {
    hardware.xiaomi-nabu.audio.ucmPackage = null;
  };
  pulse = {
    services.pulseaudio.enable = true;
  };
  check = lib.findFirst (p: (p.name or "") == "nabu-check-firmware") null config.system.checks;
  fixture = pkgs.callPackage ../firmware.nix { src = pkgs.emptyDirectory; };
  slpi = pkgs.callPackage ../slpi-firmware.nix { image = pkgs.emptyFile; };
in
assert config.boot.kernelPackages.kernel.outPath == pkgs.linuxPackages.kernel.outPath;
assert config.hardware.deviceTree.name == "override.dtb" && initrd.includeDefaultModules;
assert !config.hardware.graphics.enable && !config.hardware.wirelessRegulatoryDatabase;
assert lib.all (m: lib.elem m initrd.availableKernelModules) [
  "spi-geni-qcom"
  "nt36523_ts"
  "host_module"
];
assert lib.elem "novatek/novatek_nt36523_fw.bin" initrd.extraFirmwarePaths;
assert lib.elem "host-test.bin" initrd.extraFirmwarePaths;
assert services.rmtfs.unitConfig.ConditionPathExists == "/dev/qcom_rmtfs_mem1";
assert lib.hasSuffix "/bin/rmtfs -r -P -s" services.rmtfs.serviceConfig.ExecStart;
assert lib.hasSuffix "/bin/tqftpserv" services.tqftpserv.serviceConfig.ExecStart;
assert lib.hasInfix "qcom_rmtfs_mem1" config.services.udev.extraRules;
assert !config.networking.networkmanager.enable;
assert services.nabu-wifi-shutdown.wantedBy == [ "shutdown.target" ];
assert services.nabu-wifi-shutdown.unitConfig.RefuseManualStart;
assert lib.hasSuffix " -r ath10k_snoc" services.nabu-wifi-shutdown.serviceConfig.ExecStart;
assert
  lib.hasSuffix "/share/alsa/ucm2" path && path == userEnv.wireplumber.environment.ALSA_CONFIG_UCM2;
assert systemWide.services.wireplumber.environment.ALSA_CONFIG_UCM2 == path;
assert !(systemWide.user.services.wireplumber.environment ? ALSA_CONFIG_UCM2);
assert !(config.services.pipewire.wireplumber.extraConfig ? "40-nabu");
assert disabled optOut && !(eval optOut).config.services.pipewire.enable;
assert disabled pulse && !(eval pulse).config.services.pipewire.enable;
assert disabled { services.pipewire.enable = false; };
assert disabled { services.pipewire.audio.enable = false; };
assert disabled { services.pipewire.wireplumber.enable = false; };
assert lib.hasInfix "wlanmdsp.mbn" check.buildCommand;
assert !lib.hasInfix "slpi" check.buildCommand;
assert !lib.hasInfix "slpi" fixture.buildCommand;
assert slpi.preferLocalBuild && !slpi.allowSubstitutes;
assert lib.hasSuffix ".drv" slpi.drvPath;
assert lib.hasInfix "novatek_nt36523_fw.bin" fixture.buildCommand;
assert lib.all (unit: lib.hasSuffix ".drv" config.systemd.units.${unit}.unit.drvPath) [
  "rmtfs.service"
  "tqftpserv.service"
  "nabu-wifi-shutdown.service"
];
true
