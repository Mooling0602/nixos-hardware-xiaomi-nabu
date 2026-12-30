{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.hardware.xiaomi-nabu.audio;
  pw = config.services.pipewire;
  # A board fragment alone would hide the generic UCM loader and other cards.
  profiles = pkgs.buildEnv {
    name = "nabu-ucm2";
    paths = [
      (lib.hiPrio cfg.ucmPackage)
      pkgs.alsa-ucm-conf
    ];
    pathsToLink = [ "/share/alsa/ucm2" ];
  };
  environment.ALSA_CONFIG_UCM2 = "${profiles}/share/alsa/ucm2";
  services = {
    pipewire = { inherit environment; };
    wireplumber = { inherit environment; };
  };
in
{
  options.hardware.xiaomi-nabu.audio.ucmPackage = lib.mkOption {
    type = lib.types.nullOr lib.types.package;
    default = null;
    description = "Reviewed nabu ALSA UCM2 profiles under share/alsa/ucm2 for PipeWire and WirePlumber.";
  };

  config = lib.mkIf (cfg.ucmPackage != null) {
    assertions = [
      {
        assertion = pw.enable && pw.wireplumber.enable;
        message = "The nabu UCM integration requires host-managed PipeWire and WirePlumber.";
      }
    ];
    systemd.user.services = lib.mkIf (!pw.systemWide) services;
    systemd.services = lib.mkIf pw.systemWide services;
  };
}
