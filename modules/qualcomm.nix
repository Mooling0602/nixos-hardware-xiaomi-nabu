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
      # The board kernel provides QRTR and PD mapping. Do not start a second mapper.
      # Retry if the device appears after multi-user.target.
      services.udev.extraRules = ''
        ACTION=="add", KERNEL=="qcom_rmtfs_mem1", TAG+="systemd", ENV{SYSTEMD_WANTS}+="rmtfs.service"
      '';
      systemd.services.rmtfs = {
        description = "Qualcomm remote filesystem service";
        wantedBy = [ "multi-user.target" ];
        before = [ "NetworkManager.service" ];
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
          ExecStart = "${lib.getExe' pkgs.kmod "modprobe"} -r ath10k_snoc";
          TimeoutStartSec = "10s";
        };
      };
    })
  ];
}
