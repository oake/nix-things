{
  config,
  lib,
  options,
  pkgs,
  ...
}:
let
  cfg = config.services.eule-cec;

  matchVgm =
    attr:
    lib.concatStringsSep ", " [
      ''${attr}{idVendor}=="2e8a"''
      ''${attr}{idProduct}=="000a"''
      ''${attr}{manufacturer}=="Oake"''
      ''${attr}{product}=="Eule CEC"''
    ];
in
{
  options.services.eule-cec = {
    enable = lib.mkEnableOption "HDMI-CEC control with a Steam Controller and Flipper Video Game Module";
    package = lib.mkPackageOption pkgs "eule-cec" { };
  };

  config = lib.mkIf cfg.enable (
    {
      environment.systemPackages = [ cfg.package ];

      disko.simple.impermanence.persist.directories = [
        "/var/cache/eule-cec"
      ];

      services.udev.extraRules = ''
        ACTION=="add", SUBSYSTEM=="usb", ${matchVgm "ATTR"}, ATTR{power/wakeup}="enabled"
        SUBSYSTEM=="tty", KERNEL=="ttyACM*", ${matchVgm "ATTRS"}, SYMLINK+="eule-cec"
      '';

      systemd.services.eule-cec = {
        description = "Eule HDMI-CEC and Steam Controller";
        wantedBy = [ "multi-user.target" ];
        path = [ pkgs.systemd ];
        serviceConfig = {
          ExecStart = lib.getExe cfg.package;
          Group = "users";
          CacheDirectory = "eule-cec";
          RuntimeDirectory = "eule-cec";
          RuntimeDirectoryMode = "0750";
          Restart = "on-failure";
          RestartSec = 2;
          ProtectSystem = "strict";
          ProtectHome = true;
          NoNewPrivileges = true;
          PrivateTmp = true;
          RestrictAddressFamilies = [ "AF_UNIX" ];
        };
      };
    }
    // lib.optionalAttrs (options ? jovian.steamos.enableHdmiCecIntegration) {
      jovian.steamos.enableHdmiCecIntegration = false;
    }
  );
}
