# Complete options from all hosts, including modules no host imports yet.
{
  lib,
  specialArgs,
  modules,
  hosts,
}:
let
  inherit (specialArgs) inputs;
  inherit (hosts) nixosConfigurations darwinConfigurations;
  mergeOptions = lib.foldl' (lib.recursiveUpdateUntil (
    _: l: r:
    lib.isOption l || lib.isOption r
  )) { };

  # Hostless evaluations can refer to options declared only by consumers.
  ownModules =
    namespace:
    lib.optionals (modules ? ${namespace}) [
      modules.${namespace}.default
      { _module.check = lib.mkForce false; }
    ];
  hostless =
    namespace: mkSystem: hostPlatform:
    lib.optional (modules ? ${namespace}) (mkSystem {
      modules = [
        { nixpkgs.hostPlatform = hostPlatform; }
      ]
      ++ ownModules namespace
      ++ ownModules "common"
      ++ lib.optionals (modules ? home && inputs ? home-manager) [
        (inputs.home-manager."${namespace}Modules".default or null)
        { home-manager.sharedModules = ownModules "home"; }
      ];
      specialArgs = specialArgs // {
        hostName = "nixd";
      };
    });

  darwin = lib.optionals (inputs ? nix-darwin) (
    hostless "darwin" inputs.nix-darwin.lib.darwinSystem "aarch64-darwin"
  );
  darwinOptions = mergeOptions (map (c: c.options) (darwin ++ lib.attrValues darwinConfigurations));
  homeOptions =
    c: lib.optional (c.options ? home-manager) (c.options.home-manager.users.type.getSubOptions [ ]);
  hostHomes = lib.concatMap homeOptions (
    darwin ++ lib.attrValues (nixosConfigurations // darwinConfigurations)
  );
in
{ pkgs, system, ... }:
let
  linux = hostless "nixos" inputs.nixpkgs.lib.nixosSystem (
    if pkgs.stdenv.hostPlatform.isLinux then system else "x86_64-linux"
  );
in
{
  inherit pkgs;
  options = {
    nixos = mergeOptions (map (c: c.options) (linux ++ lib.attrValues nixosConfigurations));
    darwin = darwinOptions;
    home-manager = mergeOptions (lib.concatMap homeOptions linux ++ hostHomes);
  };
}
