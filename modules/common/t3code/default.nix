{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.t3code;
  desktop = pkgs.t3code.override { inherit (cfg) connect; };
in
{
  imports = [ ./server.nix ];

  options.programs.t3code = {
    enable = lib.mkEnableOption "T3 Code desktop";
    connect = import ./connect-options.nix { inherit lib; };
  };

  config = {
    programs.t3code.server.package = lib.mkIf cfg.enable (lib.mkDefault desktop.headless);
    environment.systemPackages = lib.optional cfg.enable desktop;
  };
}
