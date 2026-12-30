{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.hardware.xiaomi-nabu;
in
{
  options.hardware.xiaomi-nabu = {
    remoteproc.enable = lib.mkEnableOption "Qualcomm rmtfs and QRTR firmware services for nabu";
    wifiShutdown.enable = lib.mkEnableOption "unloading the nabu ath10k drivers at shutdown";
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.remoteproc.enable {
      # The 6.17 kernel provides QRTR and PD mapping. Do not start a second mapper.
      systemd.services.rmtfs = {
        description = "Qualcomm remote filesystem service";
        wantedBy = [ "multi-user.target" ];
        unitConfig.ConditionPathExists = "/dev/qcom_rmtfs_mem1";
        serviceConfig = {
          ExecStart = "${lib.getExe pkgs.rmtfs} -r -P -s";
          Restart = "on-failure";
          RestartSec = "2s";
        };
      };

      systemd.services.tqftpserv = {
        description = "Qualcomm QRTR firmware server";
        wantedBy = [ "multi-user.target" ];
        serviceConfig = {
          ExecStart = lib.getExe pkgs.tqftpserv;
          Restart = "on-failure";
          RestartSec = "2s";
        };
      };
    })

    (lib.mkIf cfg.wifiShutdown.enable {
      # A persistent oneshot with ExecStop could disconnect Wi-Fi on reconfiguration.
      systemd.services.nabu-wifi-shutdown = {
        description = "Unload nabu ath10k drivers before power-off or warm reboot";
        wantedBy = [ "shutdown.target" ];
        before = [
          "shutdown.target"
          "umount.target"
        ];
        unitConfig = {
          DefaultDependencies = false;
          RefuseManualStart = true;
          ConditionPathExists = "/sys/module/ath10k_snoc";
        };
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${lib.getExe' pkgs.kmod "rmmod"} ath10k_snoc ath10k_core";
          TimeoutStartSec = "10s";
        };
      };
    })
  ];
}
