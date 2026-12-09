{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) mkOption types;
  cfg = config.programs.t3code;
  server = cfg.server;
  settings = lib.filterAttrs (_: value: value != null) {
    T3CODE_BROWSER_EXECUTABLE = cfg.browserExecutable;
    T3CODE_RELAY_URL = cfg.connect.relayUrl;
    T3CODE_CLERK_PUBLISHABLE_KEY = cfg.connect.clerkPublishableKey;
    T3CODE_CLERK_CLI_OAUTH_CLIENT_ID = cfg.connect.clerkOauthClientId;
  };
  wrapperArgs = lib.escapeShellArgs (
    lib.concatLists (
      lib.mapAttrsToList (name: value: [
        "--set-default"
        name
        value
      ]) settings
    )
  );
  wrap =
    desktop: package:
    if settings == { } then
      package
    else
      pkgs.runCommand "${package.name}-wrapped"
        {
          nativeBuildInputs =
            if desktop && pkgs.stdenv.hostPlatform.isDarwin then
              [
                pkgs.makeBinaryWrapper
                pkgs.rcodesign
              ]
            else
              [ pkgs.makeWrapper ];
          inherit (package) meta;
        }
        (
          ''
            mkdir -p "$out/bin"
            makeWrapper ${package}/bin/t3 "$out/bin/t3" ${wrapperArgs}
          ''
          + lib.optionalString desktop ''
            makeWrapper ${package}/bin/t3code-desktop "$out/bin/t3code-desktop" ${wrapperArgs}
          ''
          + lib.optionalString (desktop && pkgs.stdenv.hostPlatform.isLinux) ''
            mkdir "$out/share"
            ln -s ${package}/share/* "$out/share/"
            rm "$out/share/applications"
            mkdir "$out/share/applications"
            substitute ${package}/share/applications/t3code.desktop "$out/share/applications/t3code.desktop" \
              --replace-fail "Exec=t3code-desktop" "Exec=$out/bin/t3code-desktop"
          ''
          + lib.optionalString (desktop && pkgs.stdenv.hostPlatform.isDarwin) ''
            ln -s ${package}/share "$out/share"
            name="T3 Code (Beta)"
            app="$out/Applications/$name.app"
            contents="$app/Contents"
            mkdir -p "$contents"/{MacOS,Resources}
            mv "$out/bin/t3code-desktop" "$contents/MacOS/$name"
            ln -s "$contents/MacOS/$name" "$out/bin/t3code-desktop"
            ${lib.getExe pkgs.python3} - "${package}/Applications/$name.app/Contents" "$contents" <<'PYTHON'
            import plistlib
            import sys
            from pathlib import Path

            source, launcher = map(Path, sys.argv[1:])
            with (source / "Info.plist").open("rb") as f:
                info = plistlib.load(f)
            info["CFBundleIdentifier"] += ".launcher"
            icon = info["CFBundleIconFile"]
            (launcher / "Resources" / icon).symlink_to(source / "Resources" / icon)
            with (launcher / "Info.plist").open("wb") as f:
                plistlib.dump(info, f)
            PYTHON
            rcodesign sign "$app"
          ''
        );

in
{
  options.programs.t3code = {
    enable = lib.mkEnableOption "T3 Code desktop";
    browserExecutable = mkOption {
      type = types.nullOr types.str;
      default = if pkgs.stdenv.hostPlatform.isLinux then lib.getExe pkgs.chromium else null;
      defaultText = lib.literalExpression "if pkgs.stdenv.hostPlatform.isLinux then lib.getExe pkgs.chromium else null";
      description = ''
        Chromium-based browser for previews and agent browser use
        (`T3CODE_BROWSER_EXECUTABLE`). Null uses upstream browser discovery.
      '';
    };

    connect = {
      relayUrl = mkOption {
        type = types.nullOr types.str;
        default = "https://t3.mrrp.win";
        description = "T3 Connect relay URL.";
      };

      clerkPublishableKey = mkOption {
        type = types.nullOr types.str;
        default = "pk_live_Y2xlcmsudDMubXJycC53aW4k";
        description = "Default Clerk publishable key for T3 Connect.";
      };

      clerkOauthClientId = mkOption {
        type = types.nullOr types.str;
        default = "yxBREiOYO8Ip5Ev5";
        description = "Default public Clerk OAuth client ID for T3 Connect CLI sign-in.";
      };
    };
    server = {
      enable = lib.mkEnableOption "the T3 Code server";
      package = mkOption {
        type = types.package;
        default = pkgs.t3code-headless;
        defaultText = lib.literalExpression "pkgs.t3code-headless";
        apply = wrap false;
        description = "Headless package to run with the configured Connect settings.";
      };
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
        default = true;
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
  config = lib.mkMerge [
    (lib.mkIf (cfg.enable || server.enable) {
      environment.systemPackages = [ (if cfg.enable then wrap true pkgs.t3code else server.package) ];
    })
    (lib.mkIf server.enable {
      programs.t3code.server.path = lib.mkAfter [
        pkgs.git
        pkgs.openssh
        "/etc/profiles/per-user/${server.user}"
        "/run/current-system/sw"
      ];

      programs.t3code.server.environment = lib.mapAttrs (_: lib.mkDefault) (
        {
          T3CODE_PORT = toString server.port;
          T3CODE_LAN = lib.boolToString server.lan;
        }
        // lib.optionalAttrs (server.host != null) { T3CODE_HOST = server.host; }
        // lib.optionalAttrs (server.baseDir != null) { T3CODE_HOME = server.baseDir; }
      );
    })
  ];
}
