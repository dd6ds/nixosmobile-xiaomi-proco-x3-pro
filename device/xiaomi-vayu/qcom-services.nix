#
# Qualcomm remote-processor helpers for SM8150 (modem, Wi-Fi, DSPs).
# Same services as Mobile NixOS' sdm845-modem quirk, with the SM8150 paths.
# rmtfs reads the modem partitions directly (-P), like on Tuxphone.
#
{ config, lib, pkgs, options, ... }:

{
  # tqftpserv and pd-mapper in Mobile NixOS read uncompressed firmware from
  # /run/current-system/sw/share/uncompressed-firmware.
  environment.pathsToLink = [ "/share/uncompressed-firmware" ];
  environment.systemPackages = [
    (pkgs.runCommand "qcom-sm8150-uncompressed-firmware-share" {
      firmwareFiles = pkgs.buildEnv {
        name = "qcom-sm8150-uncompressed-firmware";
        paths = lib.flatten options.hardware.firmware.definitions;
        pathsToLink = [ "/lib/firmware/qcom/sm8150" ];
      };
    } ''
      mkdir -p $out/share
      ln -s $firmwareFiles/lib/firmware/ $out/share/uncompressed-firmware
    '')
    pkgs.qrtr
    pkgs.libqmi
  ];

  systemd.services = {
    qrtr-ns = {
      serviceConfig = {
        ExecStart = "${pkgs.qrtr}/bin/qrtr-ns -f 1";
        Restart = "always";
      };
    };
    rmtfs = {
      wantedBy = [ "multi-user.target" ];
      requires = [ "qrtr-ns.service" ];
      after = [ "qrtr-ns.service" ];
      serviceConfig = {
        ExecStart = "${pkgs.rmtfs}/bin/rmtfs -s -r -P";
        Restart = "always";
        RestartSec = "1";
      };
    };
    tqftpserv = {
      wantedBy = [ "multi-user.target" ];
      requires = [ "qrtr-ns.service" ];
      after = [ "qrtr-ns.service" ];
      serviceConfig = {
        ExecStart = "${pkgs.tqftpserv}/bin/tqftpserv";
        Restart = "always";
      };
    };
    pd-mapper = {
      wantedBy = [ "multi-user.target" ];
      requires = [ "qrtr-ns.service" ];
      after = [ "qrtr-ns.service" ];
      serviceConfig = {
        ExecStart = "${pkgs.pd-mapper}/bin/pd-mapper";
        Restart = "always";
      };
    };
  };
}
