{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.t3code.server;
  inherit (lib) mkOption types mkIf;
  defaultUser = "t3-server";
  server = import ../common/t3code/server.nix { inherit config lib pkgs; };
in
{
  options.programs.t3code.server = {
    user = mkOption {
      type = types.str;
      default = defaultUser;
      description = ''
        User the server and every agent it spawns run as. Agent logins and
        configuration live in this user's home. The default user is created
        with its home in /var/lib/t3-server; any other user must already exist.
      '';
    };

    group = mkOption {
      type = types.str;
      default = defaultUser;
      description = "Group of the server process.";
    };

    openFirewall = mkOption {
      type = types.bool;
      default = false;
      description = "Open `port` in the firewall.";
    };

  };
  config = mkIf cfg.enable {
    users = lib.mkIf (cfg.user == defaultUser) {
      users.${defaultUser} = {
        isSystemUser = true;
        group = cfg.group;
        home = "/var/lib/t3-server";
        createHome = true;
      };
      groups.${defaultUser} = { };
    };

    networking.firewall.allowedTCPPorts = lib.optional cfg.openFirewall cfg.port;

    systemd.services.t3-server = {
      description = "T3 Code server";
      wantedBy = [ "multi-user.target" ];
      wants = [ "network-online.target" ];
      after = [ "network-online.target" ];

      inherit (server) path environment;
      serviceConfig = {
        User = cfg.user;
        Group = cfg.group;
        ExecStart = "${lib.getExe server.package} serve";
        # systemd's ~ is the home of User=
        WorkingDirectory = if cfg.workingDirectory != null then cfg.workingDirectory else "~";
        Restart = "on-failure";
        RestartSec = 5;
        # SIGTERM only the server so it can stop its agents itself; the rest is SIGKILLed once it exits
        KillMode = "mixed";
      };
    };
  };
}
