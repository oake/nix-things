{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) mkOption types;
  cfg = config.programs.t3code;
  desktop = pkgs.t3code.override { inherit (cfg) connect; };
  server = import ./server.nix { inherit config lib pkgs; };
in
{
  options.programs.t3code = {
    enable = lib.mkEnableOption "T3 Code desktop";
    connect = import ./connect-options.nix { inherit lib; };
    server = {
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
    };
  };

  config = {
    programs.t3code.server.package = lib.mkIf cfg.enable (lib.mkDefault desktop.headless);
    environment.systemPackages =
      lib.optional cfg.enable desktop ++ lib.optional (cfg.server.enable && !cfg.enable) server.package;
  };
}
