{
  config,
  lib,
  pkgs,
}:
let
  cfg = config.programs.t3code.server;
  connectDefaults = lib.filterAttrs (_: value: value != null) {
    T3CODE_RELAY_URL = config.programs.t3code.connect.relayUrl;
    T3CODE_CLERK_PUBLISHABLE_KEY = config.programs.t3code.connect.clerkPublishableKey;
    T3CODE_CLERK_CLI_OAUTH_CLIENT_ID = config.programs.t3code.connect.clerkOauthClientId;
  };
  package =
    if connectDefaults == { } then
      cfg.package
    else
      pkgs.symlinkJoin {
        name = "t3code-headless-wrapped";
        paths = [ cfg.package ];
        nativeBuildInputs = [ pkgs.makeWrapper ];
        meta.mainProgram = "t3";
        postBuild = ''
          wrapProgram "$out/bin/t3" \
            ${lib.escapeShellArgs (
              lib.concatLists (
                lib.mapAttrsToList (name: value: [
                  "--set-default"
                  name
                  value
                ]) connectDefaults
              )
            )}
        '';
      };
in
{
  inherit package;
  path = cfg.path ++ [
    pkgs.git
    pkgs.openssh
    "/etc/profiles/per-user/${cfg.user}"
    "/run/current-system/sw"
  ];

  environment = {
    T3CODE_PORT = toString cfg.port;
    T3CODE_LAN = lib.boolToString cfg.lan;
  }
  // lib.optionalAttrs (cfg.host != null) { T3CODE_HOST = cfg.host; }
  // lib.optionalAttrs (cfg.baseDir != null) { T3CODE_HOME = cfg.baseDir; }
  // lib.optionalAttrs (cfg.browserExecutable != null) {
    T3CODE_BROWSER_EXECUTABLE = cfg.browserExecutable;
  }
  // cfg.environment;

}
