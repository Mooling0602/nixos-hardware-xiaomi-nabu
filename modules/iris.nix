{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.hardware.xiaomi-nabu.iris;
  pinned = cfg.firmwareSha256 != null;
  firmware = "qcom/sm8150/xiaomi/nabu/venus.mbn";
in
{
  options.hardware.xiaomi-nabu.iris = {
    firmwareSha256 = lib.mkOption {
      type = lib.types.nullOr (lib.types.strMatching "[0-9a-f]{64}");
      default = null;
      description = ''
        Expected lowercase SHA-256 of the uncompressed Nabu Venus image.
        Check the merged firmware at system build time without authorizing
        firmware boot. A matching digest does not establish compatibility.
      '';
    };

    allowFirmwareBoot = lib.mkEnableOption ''
      experimental Iris firmware boot on opening either video node. Even
      device discovery can hang the system. Requires a reviewed firmware
      digest and a working fallback boot entry
    '';

    cachedCapture = lib.mkEnableOption "experimental Iris1 cacheable CAPTURE MMAP buffers";
  };

  config = {
    assertions = [
      {
        assertion = !cfg.allowFirmwareBoot || pinned;
        message = "Set hardware.xiaomi-nabu.iris.firmwareSha256 before allowing Iris firmware boot.";
      }
      {
        assertion = !cfg.cachedCapture || cfg.allowFirmwareBoot;
        message = "Iris cachedCapture requires hardware.xiaomi-nabu.iris.allowFirmwareBoot.";
      }
    ];

    system.checks = lib.optional pinned (
      pkgs.runCommand "nabu-check-venus" { nativeBuildInputs = [ pkgs.zstd ]; } ''
        bash ${./check-venus.sh} ${config.hardware.firmware}/lib/firmware/${firmware} ${cfg.firmwareSha256}
        touch "$out"
      ''
    );

    # NixOS copies the generic modprobe config into the initrd. Keep the
    # trial in stage 2, where the checked firmware tree is available.
    environment.etc = lib.mkIf (cfg.allowFirmwareBoot && pinned) {
      "modprobe.d/nabu-iris.conf".text = ''
        options qcom_iris allow_fw_boot=1${lib.optionalString cfg.cachedCapture " cached_capture=1"}
      '';
    };
  };
}
