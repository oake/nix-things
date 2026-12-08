{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.t3-code;
in
{
  options.programs.t3-code = {
    enable = lib.mkEnableOption "T3 Code desktop";
    connect = import ./connect-options.nix { inherit lib; };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [
      (pkgs.t3code.override { inherit (cfg) connect; })
    ];
  };
}
