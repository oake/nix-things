{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.couchplay;
in
{
  options.programs.couchplay = {
    enable = lib.mkEnableOption "CouchPlay split-screen gaming";
    package = lib.mkPackageOption pkgs "couchplay" { };

    gamingMode.enable = lib.mkEnableOption "running CouchPlay in place of Steam during Jovian Gaming Mode";
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      { environment.systemPackages = [ cfg.package ]; }
      (lib.mkIf cfg.gamingMode.enable {
        assertions = [
          {
            assertion =
              lib.attrByPath [ "jovian" "steam" "enable" ] false config
              && lib.attrByPath [ "jovian" "steam" "autoStart" ] false config;
            message = "programs.couchplay.gamingMode requires Jovian Steam with automatic login.";
          }
        ];

        # Run on the same login session after Gamescope has released the display.
        nixpkgs.overlays = lib.mkAfter [
          (_: prev: {
            jovianPackages = prev.jovianPackages.overrideScope (
              _: jovianPrev: {
                gamescope-session = jovianPrev.gamescope-session.overrideAttrs (old: {
                  postInstall = (old.postInstall or "") + ''
                    cat >> "$out/bin/start-gamescope-session" <<'EOF'

                    exec ${cfg.package}/libexec/couchplay-steam-session run
                    EOF
                  '';
                });
              }
            );
          })
        ];

        systemd.user.services.steam-launcher = {
          overrideStrategy = "asDropin";
          environment.COUCHPLAY_REPLACE_STEAM = "1";
        };
      })
    ]
  );
}
