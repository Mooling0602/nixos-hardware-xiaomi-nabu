{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.hardware.xiaomi-nabu;
  # Built-in MSM is invisible to module-based firmware collection.
  gpu = [
    "qcom/a630_sqe.fw"
    "qcom/a640_gmu.bin"
    "qcom/sm8150/xiaomi/nabu/a640_zap.mbn"
  ];
  touch = "novatek/novatek_nt36523_fw.bin";
  required =
    gpu
    ++ [ touch ]
    ++ lib.optionals cfg.remoteproc.enable [
      "qcom/sm8150/xiaomi/nabu/adsp.mbn"
      "qcom/sm8150/xiaomi/nabu/cdsp.mbn"
      "qcom/sm8150/xiaomi/nabu/modem.mbn"
      "qcom/sm8150/xiaomi/nabu/wlanmdsp.mbn"
    ];
in
{
  options.hardware.xiaomi-nabu.earlyTouch.enable =
    lib.mkEnableOption "the SPI controller, Novatek driver and touch firmware in the initrd";

  config = {
    boot.initrd = {
      extraFirmwarePaths = gpu ++ lib.optional cfg.earlyTouch.enable touch;
      availableKernelModules = lib.optionals cfg.earlyTouch.enable [
        "spi-geni-qcom"
        "nt36523_ts"
      ];
    };

    # Check the merged output, not package names or the unpacked source.
    system.checks = [
      (pkgs.runCommand "nabu-check-firmware" { } ''
        bash ${./check-firmware.sh} ${config.hardware.firmware}/lib/firmware ${lib.escapeShellArgs required}
        touch "$out"
      '')
    ];
  };
}
