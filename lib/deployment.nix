{
  lib,
  inputs,
  hosts,
}:
let
  inherit (hosts) nixosConfigurations darwinConfigurations;
  deploy-rs =
    inputs.deploy-rs
      or (throw ''deploy configurations require deploy-rs. To fix this, add `inputs.deploy-rs.url = "github:serokell/deploy-rs";` to your flake'');
  bootstrap = import ./scripts/bootstrap.nix;
  installLxc = import ./scripts/install-lxc.nix;
  lxcHosts = lib.filterAttrs (_: cfg: cfg.config.lxc.enable) nixosConfigurations;

  # Both the deploy profile and the CI check must refer to the same activation.
  hostInfo = lib.mapAttrs (
    name: cfg:
    let
      inherit (cfg) pkgs config;
      inherit (pkgs.stdenv.hostPlatform) system isDarwin;
      inherit (config.infra) deploy;
      platform = if isDarwin then "darwin" else "nixos";
      toplevel = if isDarwin then cfg.system else config.system.build.toplevel;
      main = if deploy.enable then deploy-rs.lib.${system}.activate.${platform} cfg else toplevel;
      check =
        if isDarwin then
          main
        else
          pkgs.linkFarm "check-${name}" (
            [
              {
                name = "main";
                path = main;
              }
              {
                name = "bootstrap";
                path = bootstrap pkgs name cfg;
              }
            ]
            ++ lib.optional (config.disko.simple.device != null) {
              name = "disko";
              path = config.system.build.diskoScript;
            }
          );
    in
    {
      inherit system;
      enabled = deploy.enable;
      node = {
        hostname = lib.head deploy.fqdn;
        profiles.system = {
          sshUser = "deploy";
          user = "root";
          path = main;
        }
        # deploy-rs compares paths verbatim. On Darwin /tmp is a symlink.
        // lib.optionalAttrs isDarwin { tempPath = "/private/tmp"; };
      };
      check = check // {
        meta = (check.meta or { }) // {
          infra = {
            inherit name platform;
            automatic = !isDarwin && deploy.enable && deploy.auto;
            system = toString toplevel;
            activation = toString main;
          };
        };
      };
    }
  ) (nixosConfigurations // darwinConfigurations);
in
{
  nodes = lib.mapAttrs (_: host: host.node) (lib.filterAttrs (_: host: host.enabled) hostInfo);

  checks =
    system:
    lib.concatMapAttrs (
      name: host:
      let
        prefix = if nixosConfigurations ? ${name} then "nixos" else "darwin";
      in
      lib.optionalAttrs (host.system == system) { "${prefix}-${name}" = host.check; }
    ) hostInfo;

  apps =
    pkgs:
    let
      forHosts =
        script:
        lib.mapAttrs' (
          name: cfg:
          let
            drv = script pkgs name cfg;
          in
          lib.nameValuePair drv.name {
            type = "app";
            program = "${drv}/bin/${drv.name}";
            meta.description = "Helper script ${drv.name}";
          }
        );
    in
    forHosts bootstrap nixosConfigurations // forHosts installLxc lxcHosts;
}
