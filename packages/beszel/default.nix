{
  pkgs,
  pname,
}:
let
  inherit (pkgs)
    stdenv
    buildGo127Module
    lib
    fetchFromGitHub
    nix-update-script
    buildNpmPackage
    ;
in
buildGo127Module (finalAttrs: {
  inherit pname;
  version = "0.22.0";

  # Enable the NVML collector on glibc-based Linux builds.
  tags = lib.optionals stdenv.hostPlatform.isGnu [ "glibc" ];

  src = fetchFromGitHub {
    owner = "henrygd";
    repo = "beszel";
    tag = "v${finalAttrs.version}";
    hash = "sha256-R6WqqB3ieoW4rwGnsve6WAoxWmzagAcSjqmPmGUkUmc=";
  };

  webui = buildNpmPackage {
    inherit (finalAttrs)
      pname
      version
      src
      meta
      ;

    npmFlags = [ "--legacy-peer-deps" ];

    buildPhase = ''
      runHook preBuild

      npx lingui extract --overwrite
      npx lingui compile
      node --max_old_space_size=1024000 ./node_modules/vite/bin/vite.js build

      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall

      mkdir -p $out
      cp -r dist/* $out

      runHook postInstall
    '';

    sourceRoot = "${finalAttrs.src.name}/internal/site";

    npmDepsHash = "sha256-qZy72Tu6ObQy4O+kA4MvKfVirVZjV3Tos5DPopegkk8=";
  };

  vendorHash = "sha256-OsCkz62U3hxgXSWekjxKSA5RutVpvzFFSuHJ0xHQzuk=";

  preBuild = ''
    mkdir -p internal/site/dist
    cp -r ${finalAttrs.webui}/* internal/site/dist
  '';

  checkFlags =
    let
      skippedTests = [
        # This subtest assumes enough host CPUs for an 8s CPU delta over 1s to stay below 100%.
        "TestServiceUpdateCPUPercent/subsequent_call_calculates_CPU_percentage"
        # The temporary rocm-smi executable can fail with ETXTBSY on Linux builders.
        "TestCollectorStartHelpers/rocm-smi_collector"
      ]
      ++ lib.optionals stdenv.hostPlatform.isLinux [
        # Containerized builders may deny this ioctl with EPERM instead of ENOTTY.
        "TestIoctlDeviceSizeFailure"
      ]
      ++ lib.optionals stdenv.hostPlatform.isDarwin [
        "TestCollectorStartHelpers/nvtop_collector"
        "TestCollectorStartHelpers/nvidia-smi_collector"
        "TestCollectorStartHelpers/tegrastats_collector"
        "TestNewGPUManagerPriorityNvtopFallback"
        "TestNewGPUManagerPriorityMixedCollectors"
        "TestNewGPUManagerPriorityNvmlFallbackToNvidiaSmi"
        "TestNewGPUManagerConfiguredCollectorsMustStart"
        "TestNewGPUManagerConfiguredNvmlBypassesCapabilityGate"
        "TestNewGPUManagerJetsonIgnoresCollectorConfig"
      ];
    in
    [
      "-skip=^${builtins.concatStringsSep "$|^" skippedTests}$"
      "-tags=testing,no_ui"
    ];

  postInstall = ''
    mv $out/bin/agent $out/bin/beszel-agent
    mv $out/bin/hub $out/bin/beszel-hub
  '';

  __darwinAllowLocalNetworking = true;

  passthru = {
    updateScript = nix-update-script {
      extraArgs = [
        "--subpackage"
        "webui"
      ];
    };
  };

  meta = {
    homepage = "https://github.com/henrygd/beszel";
    changelog = "https://github.com/henrygd/beszel/releases/tag/v${finalAttrs.version}";
    description = "Lightweight server monitoring hub with historical data, docker stats, and alerts";
    maintainers = with lib.maintainers; [
      bot-wxt1221
      arunoruto
      BonusPlay
    ];
    license = lib.licenses.mit;
  };
})
