{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.hardware.xiaomi-nabu.audio;
  pw = config.services.pipewire;
  board = pkgs.callPackage ../ucm.nix { manageSpeaker = true; };
  enabled = cfg.ucmPackage != null && !config.services.pulseaudio.enable;
  active = enabled && pw.enable && pw.wireplumber.enable && pw.audio.enable;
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
    default = board;
    defaultText = lib.literalExpression "pkgs.callPackage ../ucm.nix { manageSpeaker = true; }";
    description = ''
      ALSA UCM2 profiles for the built-in speakers and microphones.
      Set to null to opt out of all nabu PipeWire defaults, or supply a
      replacement package with profiles under share/alsa/ucm2.
    '';
  };

  config = lib.mkMerge [
    (lib.mkIf enabled {
      services.pipewire.enable = lib.mkDefault true;
    })
    (lib.mkIf (enabled && pw.enable && pw.wireplumber.enable) {
      services.pipewire.audio.enable = lib.mkDefault true;
    })
    (lib.mkIf active {
      services.pipewire.alsa.enable = lib.mkDefault true;
      services.pipewire.pulse.enable = lib.mkDefault true;
      systemd.user.services = lib.mkIf (!pw.systemWide) services;
      systemd.services = lib.mkIf pw.systemWide services;

      # The DSP image is required even without the optional modem services.
      system.checks =
        lib.optional (cfg.ucmPackage == board && !config.hardware.xiaomi-nabu.remoteproc.enable)
          (
            pkgs.runCommand "nabu-check-audio-firmware" { } ''
              bash ${./check-firmware.sh} ${config.hardware.firmware}/lib/firmware qcom/sm8150/xiaomi/nabu/adsp.mbn
              touch "$out"
            ''
          );

      # Initial linear volumes only. Saved routes and later host rules win.
      services.pipewire.wireplumber.extraConfig."40-nabu" = lib.mkIf (cfg.ucmPackage == board) {
        "monitor.alsa.rules" = [
          {
            matches = [ { "device.name" = "alsa_card.platform-sound"; } ];
            actions.update-props = {
              "device.routes.default-sink-volume" = 0.015625;
              "device.routes.default-source-volume" = 1.0;
            };
          }
        ];
      };
    })
  ];
}
