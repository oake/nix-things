{
  lib,
  entries,
  specialArgs,
  systemArgs,
}:
let
  inherit (specialArgs) inputs flake;
  hostDefaults = { config, lib, ... }: {
    nixpkgs.pkgs = lib.mkDefault systemArgs.${config.nixpkgs.hostPlatform.system}.pkgs;
  };

  homeManager =
    inputs.home-manager
      or (throw ''home configurations require Home Manager. To fix this, add `inputs.home-manager.url = "github:nix-community/home-manager";` to your flake'');
  homeUsers =
    path:
    lib.concatMapAttrs (
      name:
      { type, path, ... }:
      let
        home = if type == "regular" then path else path + "/home-configuration.nix";
      in
      lib.optionalAttrs (builtins.pathExists home) { ${name} = home; }
    ) (entries (path + "/users"));

  loadHost =
    hostName:
    { path, type }:
    let
      users = if type == "directory" then homeUsers path else { };
      load = class: file: mkSystem: extraArgs: {
        inherit class;
        value = mkSystem {
          specialArgs = specialArgs // { inherit hostName; } // extraArgs;
          modules = [
            hostDefaults
            (path + "/${file}")
          ]
          ++ lib.optional (users != { }) {
            imports = [
              (
                if class == "nix-darwin" then
                  homeManager.darwinModules.default
                else
                  homeManager.nixosModules.default
              )
            ];
            home-manager = {
              inherit users;
              extraSpecialArgs = specialArgs;
              useGlobalPkgs = lib.mkDefault true;
              useUserPackages = lib.mkDefault true;
            };
          };
        };
      };
      nix-darwin =
        inputs.nix-darwin
          or (throw ''${path} depends on nix-darwin. To fix this, add `inputs.nix-darwin.url = "github:Lnl7/nix-darwin";` to your flake'');
      nixos-raspberrypi =
        inputs.nixos-raspberrypi
          or (throw ''${path} depends on nixos-raspberrypi. To fix this, add `inputs.nixos-raspberrypi.url = "github:nvmd/nixos-raspberrypi";` to your flake'');
      custom = { class, value }@host: host;
    in
    if builtins.pathExists (path + "/default.nix") then
      custom (import (path + "/default.nix") { inherit flake inputs hostName; })
    else if builtins.pathExists (path + "/configuration.nix") then
      load "nixos" "configuration.nix" inputs.nixpkgs.lib.nixosSystem { }
    else if builtins.pathExists (path + "/rpi-configuration.nix") then
      load "nixos" "rpi-configuration.nix" nixos-raspberrypi.lib.nixosSystem {
        inherit nixos-raspberrypi;
      }
    else if builtins.pathExists (path + "/darwin-configuration.nix") then
      load "nix-darwin" "darwin-configuration.nix" nix-darwin.lib.darwinSystem { }
    else if users != { } then
      null
    else
      throw "host '${hostName}' does not have a configuration";

  hosts = lib.mapAttrs loadHost (entries (flake + "/hosts"));
  configurations =
    class:
    lib.concatMapAttrs (
      name: host:
      if host == null then
        { }
      else if
        !builtins.elem host.class [
          "nixos"
          "nix-darwin"
        ]
      then
        throw "host '${name}' of class '${host.class}' not supported"
      else
        lib.optionalAttrs (host.class == class) { ${name} = host.value; }
    ) hosts;
in
{
  nixosConfigurations = configurations "nixos";
  darwinConfigurations = configurations "nix-darwin";
}
