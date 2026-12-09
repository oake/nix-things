{
  config,
  lib,
  ...
}:
let
  cfg = config.programs.t3code.server;
  home = config.users.users.${cfg.user}.home or "/Users/${cfg.user}";
in
{
  options.programs.t3code.server.user = lib.mkOption {
    type = lib.types.str;
    default = config.system.primaryUser;
    defaultText = lib.literalExpression "config.system.primaryUser";
    description = "Existing macOS user that runs the server and its agents.";
  };

  config = lib.mkIf cfg.enable {
    launchd.daemons.t3-server = {
      environment = {
        HOME = home;
        PATH = lib.makeBinPath cfg.path + ":/usr/bin:/bin:/usr/sbin:/sbin";
      }
      // cfg.environment;
      serviceConfig = {
        ProgramArguments = [
          (lib.getExe cfg.finalPackage)
          "serve"
        ];
        UserName = cfg.user;
        WorkingDirectory = if cfg.workingDirectory != null then cfg.workingDirectory else home;
        RunAtLoad = true;
        KeepAlive = {
          SuccessfulExit = false;
        };
        ThrottleInterval = 5;
      };
    };
  };
}
