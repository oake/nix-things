{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) mkOption types;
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
  options.programs.t3code.server = {
    enable = lib.mkEnableOption "the T3 Code server";
    package = lib.mkPackageOption pkgs "t3code-headless" { };
    host = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = "127.0.0.1";
      description = ''
        Interface to bind (`T3CODE_HOST`). Null binds 0.0.0.0 restricted to
        private-network clients when `lan` is set, and loopback otherwise.
        An explicit host disables the private-network restriction.
      '';
    };

    port = mkOption {
      type = types.port;
      default = 3773;
      description = "HTTP/WebSocket port (`T3CODE_PORT`).";
    };

    lan = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Accept connections from private networks, not only this machine
        (`T3CODE_LAN`). Needed when a reverse proxy on another host forwards
        to the server.
      '';
    };

    baseDir = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = "/var/lib/t3-server/.t3";
      description = "T3 Code data directory (`T3CODE_HOME`); null uses ~/.t3 of `user`.";
    };

    workingDirectory = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "Default working directory for provider sessions; null uses the home of `user`.";
    };

    browserExecutable = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = lib.literalExpression "lib.getExe pkgs.chromium";
      description = ''
        Chromium-based browser for previews and agent browser use
        (`T3CODE_BROWSER_EXECUTABLE`). Null uses upstream browser discovery.
      '';
    };

    path = mkOption {
      type = types.listOf (types.either types.package types.str);
      default = [ ];
      example = lib.literalExpression ''[ pkgs.nodejs "/etc/profiles/per-user/alice" ]'';
      description = ''
        Extra packages, or prefixes whose `bin` directory is used, on the
        server's PATH. Agents (codex, claude, opencode, …) are found here.
        The user's home-manager profile and the system profile are always
        included after these.
      '';
    };

    environment = mkOption {
      type = types.attrsOf types.str;
      default = { };
      example = {
        T3CODE_SERVER_BROWSER_SANDBOX = "0";
      };
      description = "Extra environment variables for the server.";
    };
    finalPackage = mkOption {
      type = types.package;
      internal = true;
      readOnly = true;
      default = package;
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = lib.optional (!config.programs.t3code.enable) cfg.finalPackage;
    programs.t3code.server.path = lib.mkAfter [
      pkgs.git
      pkgs.openssh
      "/etc/profiles/per-user/${cfg.user}"
      "/run/current-system/sw"
    ];

    programs.t3code.server.environment = lib.mapAttrs (_: lib.mkDefault) (
      {
        T3CODE_PORT = toString cfg.port;
        T3CODE_LAN = lib.boolToString cfg.lan;
      }
      // lib.optionalAttrs (cfg.host != null) { T3CODE_HOST = cfg.host; }
      // lib.optionalAttrs (cfg.baseDir != null) { T3CODE_HOME = cfg.baseDir; }
      // lib.optionalAttrs (cfg.browserExecutable != null) {
        T3CODE_BROWSER_EXECUTABLE = cfg.browserExecutable;
      }
    );
  };

}
