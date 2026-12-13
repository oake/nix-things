{
  lib,
  entries,
  publisher,
}:
let
  discover = root: {
    packages =
      removeAttrs (entries (root + "/packages")) [ "kernel" ]
      // lib.optionalAttrs (builtins.pathExists (root + "/package.nix")) {
        default.path = root + "/package.nix";
      };
    kernel = entries (root + "/packages/kernel");
    pins = lib.optionalAttrs (builtins.pathExists (root + "/package-pins.nix")) (
      import (root + "/package-pins.nix")
    );
  };

  isFramework = toString publisher.flake == toString ../.;
  shared = if isFramework then local else discover ../.;
  local = discover publisher.flake;
  pins = shared.pins // local.pins;

  pinOverlay =
    _: prev:
    lib.mapAttrs (
      name:
      {
        version,
        override,
        keepPinned ? false,
      }:
      let
        package = prev.${name};
        pinned = package.overrideAttrs (finalAttrs: old: override finalAttrs old // { inherit version; });
      in
      if keepPinned || lib.versionOlder package.version version then
        pinned.overrideAttrs (old: {
          passthru = old.passthru or { } // {
            packagePin = true;
            updateScript = null;
          };
        })
      else
        lib.warn "package-pins.nix: using the upstream ${name} v${package.version}, remove your v${version} pin" package
    ) pins;

  mkPackages =
    packages: pkgs:
    let
      scope = lib.makeScope lib.callPackageWith (
        self:
        publisher
        // {
          inherit pkgs;
          system = pkgs.stdenv.hostPlatform.system;
          packageSet = lib.mapAttrs (
            pname: { path, ... }: self.newScope { inherit pname; } path { }
          ) packages;
        }
      );
    in
    scope.packageSet;

  packagesOverlay = final: _: mkPackages (shared.packages // local.packages) final;

  kernelOverlay = final: prev: {
    kernelPackagesExtensions = prev.kernelPackagesExtensions ++ [
      (
        kernel: _:
        lib.mapAttrs (
          pname:
          { path, ... }:
          kernel.callPackage path {
            pkgs = final;
            inherit pname;
          }
        ) (shared.kernel // local.kernel)
      )
    ];
  };
in
{
  overlays = lib.optional (pins != { }) pinOverlay ++ [
    packagesOverlay
    kernelOverlay
  ];

  # Consumers inherit the overlays, but only publish their own entries.
  outputs =
    pkgs:
    lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux (
      lib.mapAttrs (name: _: pkgs.linuxPackages.${name}) local.kernel
    )
    // lib.filterAttrs (_: pkg: pkg.passthru.packagePin or false) (
      lib.mapAttrs (name: _: pkgs.${name}) local.pins
    )
    # A consumer's packageSet argument must not include inherited packages.
    // (
      if isFramework then
        lib.mapAttrs (name: _: pkgs.${name}) local.packages
      else
        mkPackages local.packages pkgs
    );
}
