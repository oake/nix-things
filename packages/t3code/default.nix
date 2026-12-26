{
  pkgs,
  pname,
  desktop ? true,
  enableResourceMonitor ? true,
  enableTelemetry ? false,
}:
let
  inherit (pkgs)
    cacert
    cctools
    cloudflared
    copyDesktopItems
    electron_44
    fetchFromGitHub
    fetchPnpmDeps
    installShellFiles
    jq
    lib
    libicns
    libsecret
    makeBinaryWrapper
    makeDesktopItem
    nix-update-script
    node-gyp
    nodejs_26
    pkg-config
    pnpmConfigHook
    pnpm_12
    python3
    rcodesign
    rustPlatform
    spdx-license-list-data
    stdenv
    xcbuild
    ;
in
stdenv.mkDerivation (
  finalAttrs:
  let
    # The resource monitor sidecar is a separate Rust binary that upstream only
    # builds in its electron-builder pipeline, not in `build:desktop`. The server
    # checks this variable before any bundled location, and the desktop app's
    # server child inherits it.
    wrapperArgs = [
      "--set"
      "T3CODE_CLOUDFLARED_PATH"
      (lib.getExe cloudflared)
    ]
    ++ lib.optionals desktop [
      "--set-default"
      "T3CODE_TELEMETRY_ENABLED"
      (lib.boolToString enableTelemetry)
    ]
    ++ lib.optionals enableResourceMonitor [
      "--set-default"
      "T3CODE_RESOURCE_MONITOR_PATH"
      (lib.getExe finalAttrs.passthru.resourceMonitor)
    ];

    serverDir = "${finalAttrs.passthru.headless}/libexec/t3code-headless/apps/server";
    appName = "T3 Code (Beta)";
    electron = electron_44;
    # Upstream package.json requires Node.js 26; the nixpkgs default is still 24.
    nodejs = nodejs_26;
    pnpm = pnpm_12;
    desktopIcon =
      if stdenv.hostPlatform.isDarwin then
        "assets/prod/black-macos-1024.png"
      else
        "assets/prod/black-universal-1024.png";

  in
  {
    inherit pname;
    version = "0.1.18";
    strictDeps = true;
    __structuredAttrs = true;

    src = fetchFromGitHub {
      owner = "pingdotgg";
      repo = "t3code";
      tag = "v${finalAttrs.version}";
      hash = "sha256-XZCFcfX3hXEYxmWjqo+18tLf/pGuvkUye1K8WXK9L04=";
    };

    # The v0.1.18 lockfile pins undici directly while the server uses the catalog.
    # TODO: remove when fixed
    patches = [
      ./undici-lockfile.patch
      ./runtime-connect.patch
    ];

    postPatch =
      if desktop then
        ''
          # Nix supplies the already-built server and web assets.
          substituteInPlace apps/desktop/vite.config.ts \
            --replace-fail 'dependsOn: ["t3#build"],' 'dependsOn: [],'
          ln -s ${serverDir}/dist apps/server/dist
        ''
        + lib.optionalString stdenv.hostPlatform.isLinux ''
          # Electron treats the Nix build as unpackaged and omits the dock icon.
          substituteInPlace apps/desktop/src/app/DesktopLinuxUrlHandler.ts \
            --replace-fail 'input.iconPath === undefined ? []' 'input.iconPath === undefined ? ["Icon=t3code"]'
        ''
      else
        ''
          # NixOS needs a packaged browser instead of the upstream download.
          substituteInPlace apps/server/src/preview/PreviewBrowser.ts \
            --replace-fail \
              '  return PreviewBrowser.of({ executable, installed });' \
              '  const override = process.env.T3CODE_BROWSER_EXECUTABLE;
            if (override) {
              return PreviewBrowser.of({
                executable: Effect.succeed(override),
                installed: Effect.succeed(Option.some(override)),
              });
            }
            return PreviewBrowser.of({ executable, installed });'

          mkdir -p .generated/third-party-licenses/spdx/v3.28.0
          cp ${spdx-license-list-data.json}/json/details/*.json \
            .generated/third-party-licenses/spdx/v3.28.0
        '';

    nativeBuildInputs = [
      makeBinaryWrapper
      node-gyp
      nodejs
      python3
      pnpmConfigHook
      pnpm
      cacert
    ]
    ++ lib.optionals desktop [
      installShellFiles
      jq
    ]
    ++ lib.optionals (desktop && stdenv.hostPlatform.isLinux) [
      copyDesktopItems
      pkg-config
    ]
    ++ lib.optionals (desktop && stdenv.hostPlatform.isDarwin) [
      cctools.libtool
      libicns
      rcodesign
      xcbuild
    ];

    buildInputs = lib.optionals (desktop && stdenv.hostPlatform.isLinux) [ libsecret ];

    pnpmWorkspaces = [
      # `...` suffix is used to also include other workspace packages that are
      # directly or indirectly depended on by the listed packages, such as
      # `@t3tools/contracts` and `@t3tools/shared`.
      "@t3tools/monorepo"
      "t3..."
      (if desktop then "@t3tools/desktop..." else "@t3tools/web...")
      "@t3tools/scripts..."
    ];

    pnpmDeps = fetchPnpmDeps {
      inherit pnpm;
      inherit (finalAttrs)
        pname
        version
        src
        pnpmWorkspaces
        ;

      patches = [ ./undici-lockfile.patch ];
      fetcherVersion = 5;
      hash =
        if desktop then
          "sha256-17nEz52MVS4lZkP5sPaOuLJAxJvj8AUhn0M5lm3eUZA="
        else
          "sha256-liUoHe08X67Qpxoyzwkasuu4kV7Q6rvXg+3xqmmbUgw=";
    };

    buildPhase = ''
      runHook preBuild

      # Keep the upstream production defaults for any unset Connect options.
      cp .env.example .env

      # pnpm otherwise detects the package version updates below as
      # dependency drift and runs another install, including lifecycle scripts.
      export pnpm_config_verify_deps_before_run=false

      node scripts/update-release-package-versions.ts ${finalAttrs.version}

      export npm_config_nodedir=${nodejs}
      ${lib.optionalString desktop "export ELECTRON_SKIP_BINARY_DOWNLOAD=1"}
      # Exclude the `@t3tools/monorepo` workspace from the pending rebuild since
      # `vp config` needs git
      pnpm rebuild --pending "''${pnpmInstallFlags[@]}" --filter '!@t3tools/monorepo'
      pnpm vp run --filter ${if desktop then "@t3tools/desktop" else "t3"} build

      runHook postBuild
    '';

    # Many dependencies vendors many prebuilt native artifacts for non-host
    # platforms, and some of those binaries are statically linked. Let fixup
    # handle wrappers, shebangs, and stripping, but skip patchelf on the
    # vendored tree.
    dontStrip = desktop && stdenv.hostPlatform.isDarwin; # Preserve the signed Electron bundle.
    dontPatchELF = true;
    # The tmpdir audit hook also shells out to patchelf while scanning every
    # vendored ELF for leaked build paths. That produces spurious warnings on
    # some dependencies' static foreign-platform binaries.
    noAuditTmpdir = true;

    installPhase = ''
      runHook preInstall
      dest="$out/libexec/${pname}"
      mkdir -p "$dest/apps"
      ${
        if desktop then
          ''
            ln -s ${serverDir} "$dest/apps/server"
          ''
        else
          ''
            mkdir "$dest/apps/server"
            cp -r --no-preserve=mode apps/server/{package.json,dist} "$dest/apps/server/"
          ''
      }

      node --input-type=module - ${if desktop then "desktop" else "server"} \
        < ${./runtime-modules.mjs} > "$TMPDIR/t3-runtime-files"
      xargs -0 cp -r --parents --no-preserve=mode -t "$dest" < "$TMPDIR/t3-runtime-files"

      makeWrapper ${lib.getExe nodejs} "$out"/bin/t3 \
        --add-flags "$dest"/apps/server/dist/bin.mjs \
        ${lib.escapeShellArgs wrapperArgs}
    ''
    + lib.optionalString desktop ''
      mkdir -p "$dest/apps/desktop/prod-resources"
      cp -r --no-preserve=mode apps/desktop/dist-electron "$dest/apps/desktop/"
      # Electron derives its keychain identity from the app name.
      jq '.name = "t3code" | del(.productName)' apps/desktop/package.json \
        > "$dest/apps/desktop/package.json"
      install -m444 ${desktopIcon} "$dest/apps/desktop/prod-resources/icon.png"
    ''
    + lib.optionalString (desktop && stdenv.hostPlatform.isLinux) ''
      makeWrapper ${lib.getExe electron} "$out"/bin/t3code-desktop \
        --add-flags "$dest"/apps/desktop \
        --inherit-argv0 \
        ${lib.escapeShellArgs wrapperArgs}
      install -Dm755 native/browser-secret/build/${stdenv.hostPlatform.node.arch}/t3-browser-secret \
        "$dest/apps/desktop/prod-resources/browser-secret/t3-browser-secret"
    ''
    + lib.optionalString stdenv.hostPlatform.isDarwin ''
      # node-pty tries to chmod this helper at runtime, but the Nix store is
      # immutable by then.
      find "$dest" \
        -path '*/node-pty/prebuilds/darwin-*/spawn-helper' \
        -exec chmod 755 {} +
    ''
    + lib.optionalString (desktop && stdenv.hostPlatform.isDarwin) ''
      stage="$TMPDIR/t3-mac-app"
      mkdir -p "$stage" "$out/Applications"
      png2icns "$stage/icon.icns" ${desktopIcon}
      jq '{name, version, main: "boot.cjs"}' "$dest/apps/desktop/package.json" > "$stage/package.json"
      cat > "$stage/boot.cjs" <<EOF
      require("electron").app.setAppPath("$dest");
      require("$dest/apps/desktop/dist-electron/boot.cjs");
      EOF
      # electron-builder preserves the source modes when copying Electron, then edits its plists.
      mkdir "$TMPDIR/electron-dist"
      cp -R "${electron.dist}/Electron.app/." "$TMPDIR/electron-dist/Electron.app"
      chmod -R u+w "$TMPDIR/electron-dist"
      builder="$PWD/apps/desktop/node_modules/.bin/electron-builder"
      (cd "$stage" && "$builder" \
        --config ${
          pkgs.writeText "t3code-mac.json" (
            builtins.toJSON {
              appId = "com.t3tools.t3code";
              productName = appName;
              electronVersion = electron.version;
              electronDist = "../electron-dist";
              npmRebuild = false;
              files = [
                "boot.cjs"
              ];
              mac = {
                icon = "icon.icns";
                identity = null;
                extendInfo = {
                  CFBundleName = appName;
                  CFBundleDisplayName = appName;
                  LSEnvironment = {
                    T3CODE_CLOUDFLARED_PATH = lib.getExe cloudflared;
                    T3CODE_TELEMETRY_ENABLED = lib.boolToString enableTelemetry;
                  }
                  // lib.optionalAttrs enableResourceMonitor {
                    T3CODE_RESOURCE_MONITOR_PATH = lib.getExe finalAttrs.passthru.resourceMonitor;
                  };
                  NSLocalNetworkUsageDescription = "T3 Code connects to devices on your local network for remote environments and commands run by terminals and coding agents.";
                };
              };
            }
          )
        } --mac dir --arm64 --publish never)
      mv "$stage"/dist/mac*/"${appName}.app" "$out/Applications/"
      app="$out/Applications/${appName}.app"
      rcodesign sign "$app"
      makeWrapper "$app/Contents/MacOS/${appName}" "$out/bin/t3code-desktop" ${lib.escapeShellArgs wrapperArgs}
    ''
    + lib.optionalString desktop ''
      mkdir --parents \
        "$out"/share/icons/hicolor/{1024x1024,scalable}/apps
      install --mode=444 ${desktopIcon} \
        "$out"/share/icons/hicolor/1024x1024/apps/t3code.png
      install --mode=444 assets/prod/logo.svg \
        "$out"/share/icons/hicolor/scalable/apps/t3code.svg
    ''
    + ''
      find "$dest" -name '*.map' -type f -delete
      runHook postInstall
    '';

    postInstall = lib.optionalString (desktop && stdenv.buildPlatform.canExecute stdenv.hostPlatform) ''
      for shell in bash fish zsh; do
        installShellCompletion --cmd t3 --"$shell" <("$out/bin/t3" --completions "$shell")
      done
    '';

    postFixup = lib.optionalString (!desktop && stdenv.hostPlatform.isLinux) ''
      # Electron's Node runtime does not provide libstdc++ for the bundled node-pty prebuild
      for module in "$out/libexec/${pname}"/node_modules/.pnpm/node-pty@*/node_modules/node-pty/prebuilds/linux-${stdenv.hostPlatform.node.arch}/pty.node; do
        patchelf --add-rpath ${lib.makeLibraryPath [ stdenv.cc.cc.lib ]} "$module"
      done
    '';

    desktopItems = lib.optionals desktop [
      (makeDesktopItem {
        name = "t3code";
        desktopName = appName;
        comment = "Minimal web GUI for coding agents";
        exec = "t3code-desktop %U";
        terminal = false;
        icon = "t3code";
        startupWMClass = "t3code";
        categories = [ "Development" ];
      })
    ];

    passthru = {
      updateScript =
        if desktop then
          nix-update-script {
            extraArgs = [
              "--use-github-releases"
              "--version-regex"
              "^v([0-9]+[.][0-9]+[.][0-9]+)$"
              "--subpackage"
              "resourceMonitor"
              "--subpackage"
              "headless"
            ];
          }
        else
          null;

      resourceMonitor = rustPlatform.buildRustPackage {
        pname = "t3code-resource-monitor";
        inherit (finalAttrs) version src;
        sourceRoot = "${finalAttrs.src.name}/native/resource-monitor";
        cargoHash = "sha256-QartZALjE2BxgfKcV3CJjtG6oSNE/Vcbz2ESx1UrRbk=";
        nativeCheckInputs = lib.optionals stdenv.hostPlatform.isDarwin [
          pkgs.darwin.ps
          pkgs.coreutils
        ];

        # The macOS test uses BSD date's -r syntax for Unix timestamps.
        postPatch = lib.optionalString stdenv.hostPlatform.isDarwin ''
          substituteInPlace src/main.rs \
            --replace-fail '"-r",' '"--date",' \
            --replace-fail '&(row.start_time_micros / 1_000_000).to_string(),' \
              '&format!("@{}", row.start_time_micros / 1_000_000),'
        '';

        meta.mainProgram = "t3-resource-monitor";
      };
    }
    // lib.optionalAttrs desktop {
      headless = pkgs.t3code.override {
        inherit enableResourceMonitor;
        pname = "t3code-headless";
        desktop = false;
      };
    };

    meta = {
      description = if desktop then "Minimal web GUI for coding agents" else "Headless T3 Code server";
      homepage = "https://t3.codes";
      downloadPage = "https://t3.codes/download";
      changelog = "https://github.com/pingdotgg/t3code/releases/tag/${finalAttrs.src.tag}";
      license = lib.licenses.mit;
      mainProgram = if desktop then "t3code-desktop" else "t3";
      platforms = [
        "aarch64-darwin"
        "aarch64-linux"
        "x86_64-linux"
      ];
    };
  }
)
