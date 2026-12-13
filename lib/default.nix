# Based on https://github.com/numtide/blueprint
{ inputs, ... }:
let
  frameworkInputs = inputs;
  inherit (inputs.nixpkgs) lib;

  readDir = path: lib.optionalAttrs (builtins.pathExists path) (builtins.readDir path);

  # A foo.nix file takes precedence over a foo/ directory.
  entries =
    path:
    let
      contents = readDir path;
      dirs = lib.filterAttrs (_: type: type == "directory") contents;
      files = lib.filterAttrs (name: type: type != "directory" && lib.hasSuffix ".nix" name) contents;
      entry = name: type: {
        inherit type;
        path = path + "/${name}";
      };
    in
    lib.mapAttrs entry dirs
    // lib.mapAttrs' (
      name: type: lib.nameValuePair (lib.removeSuffix ".nix" name) (entry name type)
    ) files;

  filterPlatforms =
    system:
    lib.filterAttrs (_: pkg: (pkg.meta.platforms or [ ]) == [ ] || lib.elem system pkg.meta.platforms);

  withPrefix = prefix: lib.mapAttrs' (name: lib.nameValuePair "${prefix}${name}");
in
{
  mkFlake =
    {
      inputs,
      nixpkgs ? { },
      systems ?
        inputs.systems or [
          "aarch64-linux"
          "x86_64-linux"
          "aarch64-darwin"
        ],
    }:
    let
      flake = inputs.self;
      publisher = {
        inherit flake;
        inputs = frameworkInputs // inputs;
      };
      specialArgs = publisher // {
        self = throw "self was renamed to flake";
      };

      # Only unwrap modules taking publisher arguments. Ordinary module arguments
      # are supplied by the consuming host's module system.
      loadModule =
        _:
        { path, ... }:
        let
          module = import path;
        in
        if
          builtins.isFunction module
          && removeAttrs (builtins.functionArgs module) (builtins.attrNames publisher) == { }
        then
          lib.setDefaultModuleLocation path (module publisher)
        else
          path;

      modules = lib.mapAttrs (
        namespace: _:
        let
          members = lib.mapAttrs loadModule (entries (flake + "/modules/${namespace}"));
        in
        members // { default.imports = lib.attrValues (removeAttrs members [ "default" ]); }
      ) (lib.filterAttrs (_: type: type == "directory") (readDir (flake + "/modules")));

      packageDefs = import ./packages.nix { inherit lib entries publisher; };

      # One configured package set per system, shared by hosts and flake outputs.
      pkgsConfig = lib.recursiveUpdate { config.allowUnfree = true; } nixpkgs;
      overlays = (pkgsConfig.overlays or [ ]) ++ packageDefs.overlays;
      systemArgs = lib.genAttrs (if lib.isList systems then systems else import systems) (
        system:
        lib.makeScope lib.callPackageWith (
          _:
          publisher
          // {
            inherit system;
            pkgs = import publisher.inputs.nixpkgs {
              inherit system overlays;
              inherit (pkgsConfig) config;
            };
          }
        )
      );
      eachSystem = f: lib.mapAttrs (_: f) systemArgs;

      hosts = import ./hosts.nix {
        inherit
          lib
          entries
          specialArgs
          systemArgs
          ;
      };
      deployment = import ./deployment.nix {
        inherit lib hosts;
        inherit (publisher) inputs;
      };

      packages =
        lib.traceIf (builtins.pathExists (flake + "/pkgs")) "blueprint: the /pkgs folder is now /packages"
          (eachSystem ({ system, pkgs, ... }: filterPlatforms system (packageDefs.outputs pkgs)));

      checks = entries (flake + "/checks");
      checksFor =
        args@{ system, pkgs, ... }:
        let
          packageChecks = lib.concatMapAttrs (
            name: package:
            {
              ${name} = package;
            }
            // withPrefix "${name}-" (filterPlatforms system (package.passthru.tests or { }))
          ) packages.${system};
          customChecks = lib.mapAttrs (pname: { path, ... }: import path (args // { inherit pname; })) checks;
        in
        lib.optionalAttrs (system == "x86_64-linux") {
          formatting = pkgs.runCommand "formatter-check" { buildInputs = [ pkgs.nixfmt-tree ]; } ''
            cp -R ${flake} source
            chmod -R u+w source
            treefmt --ci --walk filesystem --tree-root source source
            touch "$out"
          '';
        }
        // withPrefix "pkgs-" packageChecks
        // deployment.checks system
        // filterPlatforms system customChecks;
    in
    hosts
    // {
      inherit packages;
      formatter = eachSystem ({ pkgs, ... }: pkgs.nixfmt-tree);
      lib = lib.optionalAttrs (builtins.pathExists (flake + "/lib")) (
        import (flake + "/lib") specialArgs
      );
      commonModules = modules.common or { };
      darwinModules = modules.darwin or { };
      homeModules = modules.home or { };
      nixosModules = modules.nixos or { };
      deploy.nodes = deployment.nodes;
      apps = eachSystem ({ pkgs, ... }: deployment.apps pkgs);
      checks = eachSystem checksFor;
      nixd = eachSystem (
        import ./nixd.nix {
          inherit
            lib
            specialArgs
            modules
            hosts
            ;
        }
      );
    };
}
