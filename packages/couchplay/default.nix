{
  pkgs,
  pname,
}:
let
  inherit (pkgs) lib kdePackages;

  # Hide Gamescope's host cursor fallback while keeping the nested client's cursor.
  gamescope = pkgs.gamescope.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
        substituteInPlace src/Backends/WaylandBackend.cpp \
          --replace-fail 'if ( bUseHostCursor && m_pDefaultCursorSurface )' \
            'if ( bUseHostCursor && m_pDefaultCursorSurface && getenv( "COUCHPLAY_HIDE_HOST_CURSOR" ) )
              wl_pointer_set_cursor( m_pPointer, m_uPointerEnterSerial, nullptr, 0, 0 );
          else if ( bUseHostCursor && m_pDefaultCursorSurface )'

        # Steam's container rebuilds XDG_RUNTIME_DIR but shares the player's private /tmp.
        substituteInPlace src/Utils/TempFiles.cpp \
          --replace-fail '#include <cstdlib>' '#include <cstdlib>
      #include <cstring>' \
          --replace-fail 'const char *pXDGPath = getenv( "XDG_RUNTIME_DIR" );' \
            'const char *pXDGPath = getenv( "XDG_RUNTIME_DIR" );
          if ( getenv( "COUCHPLAY_SANDBOX_ID" ) && std::strcmp( pszTemplate, k_szGamescopeTempMangoappTemplate ) == 0 )
              pXDGPath = "/tmp";'

        # Write text rather than including the C string terminator in MangoApp's option name.
        substituteInPlace src/main.cpp \
          --replace-fail 'const char szDefaultConfig[] = "no_display";' 'const char szDefaultConfig[] = "no_display\n";' \
          --replace-fail 'fwrite( szDefaultConfig, 1, sizeof( szDefaultConfig ), pMangoConfigFile );' \
            'fwrite( szDefaultConfig, 1, sizeof( szDefaultConfig ) - 1, pMangoConfigFile );'
    '';
  });

  runtimePath = lib.makeBinPath [
    pkgs.bubblewrap
    pkgs.dbus
    gamescope
    pkgs.mangohud
  ];
in
pkgs.stdenv.mkDerivation (finalAttrs: {
  inherit pname;
  version = "0.7.0";

  src = pkgs.fetchFromGitHub {
    owner = "hikaps";
    repo = "couchplay";
    tag = "v${finalAttrs.version}";
    hash = "sha256-VITiDsqUTTbYRBnVil62S1eDBonSIOtluLrmeLf2RTo=";
  };

  patches = [
    ./native-steam-puck.patch
    ./steam-puck-exit-chord.patch
  ];

  strictDeps = true;
  nativeBuildInputs = [
    pkgs.cmake
    pkgs.makeWrapper
    pkgs.pkg-config
    pkgs.wayland-scanner
    kdePackages.extra-cmake-modules
    kdePackages.wrapQtAppsHook
  ];

  buildInputs = with kdePackages; [
    kconfig
    kcoreaddons
    kdbusaddons
    kglobalaccel
    ki18n
    kiconthemes
    kirigami
    qqc2-desktop-style
    qtbase
    qtdeclarative
    qtwayland
    pkgs.pipewire
    pkgs.wayland
  ];

  cmakeFlags = [
    (lib.cmakeBool "BUILD_TESTING" false)
  ];

  postPatch = ''
    # Steam can see the NixOS system profile from both its launcher and client.
    substituteInPlace src/core/SteamShortcutManager.cpp \
      --replace-fail 'QStringLiteral("/usr/bin/couchplay-gamemode"),' \
        'QStringLiteral("/nix/var/nix/profiles/system/sw/bin/couchplay-gamemode"),
                                    QStringLiteral("/usr/bin/couchplay-gamemode"),' \
      --replace-fail 'info.isExecutable() && !info.isSymLink()' \
        'info.isExecutable()
            && (!info.isSymLink() || candidate == QLatin1String("/nix/var/nix/profiles/system/sw/bin/couchplay-gamemode"))'

    # Steam's runtime can shadow the default session bus config of the player sandbox.
    substituteInPlace src/core/SandboxCommand.cpp \
      --replace-fail '#include "SandboxCommand.h"' '#include "SandboxCommand.h"
    #include <QtCore/qtenvironmentvariables.h>' \
      --replace-fail 'QStringLiteral("dbus-run-session") << QStringLiteral("--")' \
        'QStringLiteral("${lib.getExe' pkgs.dbus "dbus-run-session"}")
         << QStringLiteral("--config-file=${pkgs.dbus}/share/dbus-1/session.conf") << QStringLiteral("--")' \
      --replace-fail '<< QStringLiteral("DBUS_SESSION_BUS_ADDRESS");' \
        '<< QStringLiteral("DBUS_SESSION_BUS_ADDRESS");

        // Let nested Gamescope identify installer windows from the nested Steam launch.
        // Otherwise it picks up the outer shortcut ID from the inherited cgroup path.
        if (qEnvironmentVariable("SteamClientLaunch") == QStringLiteral("1")) {
            argv << QStringLiteral("--unshare-cgroup");
        }

        // Each player starts its own Steam client on a single Xwayland display,
        // even when the host launched CouchPlay as a Steam shortcut.
        for (const QString &name : {QStringLiteral("STEAM_STEAMRT_RECURSION_GUARD"),
                                    QStringLiteral("STEAM_MULTIPLE_XWAYLANDS"),
                                    QStringLiteral("SteamAppId"), QStringLiteral("SteamGameId"),
                                    QStringLiteral("SteamOverlayGameId"), QStringLiteral("SteamClientLaunch")}) {
            argv << QStringLiteral("--unsetenv") << name;
        }

        // MangoApp frame statistics use a SysV queue shared by processes in this sandbox.
        // Give each player its own queue and let Gamescope create a fresh overlay config.
        if (spec.gamescopeArgs.contains(QStringLiteral("--mangoapp"))) {
            argv << QStringLiteral("--unshare-ipc");
            argv << QStringLiteral("--unsetenv") << QStringLiteral("MANGOHUD_CONFIGFILE");
        }'

    # KWin uses --wayland-display for the parent display and --socket for clients.
    substituteInPlace scripts/couchplay-gamemode.sh \
      --replace-fail 'set -euo pipefail' 'set -euo pipefail

    if [[ "''${XDG_CURRENT_DESKTOP:-}" == gamescope && "''${COUCHPLAY_REPLACE_STEAM:-}" == 1 ]]; then
        exec '"$out"'/libexec/couchplay-steam-session start "$@"
    fi' \
      --replace-fail '--wayland-display "$CP_WAYLAND_DISPLAY"' '--socket "$CP_WAYLAND_DISPLAY"' \
      --replace-fail 'for _ in $(seq 1 20); do' 'for _ in $(seq 1 20); do
        if ! kill -0 "$KWIN_PID" 2>/dev/null; then
            echo "Error: KWin exited during startup." >&2
            exit 1
        fi' \
      --replace-fail 'CP_WAYLAND_DISPLAY="couchplay-$$"' '
    # Gaming Mode may expose its output size only on the parent Xwayland display.
    if [[ -n "''${DISPLAY:-}" && ( -z "''${GAMESCOPE_WIDTH:-}" || -z "''${GAMESCOPE_HEIGHT:-}" ) ]] &&
        screen=$(LC_ALL=C ${lib.getExe' pkgs.xwininfo "xwininfo"} -root 2>/dev/null) &&
        [[ $screen =~ -geometry[[:space:]]+([0-9]+)x([0-9]+) ]]; then
        GAMESCOPE_WIDTH="''${GAMESCOPE_WIDTH:-''${BASH_REMATCH[1]}}"
        GAMESCOPE_HEIGHT="''${GAMESCOPE_HEIGHT:-''${BASH_REMATCH[2]}}"
    fi

    CP_WAYLAND_DISPLAY="couchplay-$$"'
    patchShebangs scripts/couchplay-gamemode.sh

    substituteInPlace src/core/SteamConfigManager.cpp \
      --replace-fail '    // compatdata (Proton prefixes: saves, settings) is deliberately never shared.' \
        '    // Reuse the existing per-player prefix for a game in a shared library.
    // Both paths stay private to this player, and the mount leaves any alternate prefix intact.
    const SteamPaths playerSteam = getTargetSteamPaths(player);
    if (playerSteam.valid) {
        const QDir compatdata(playerSteam.steamRoot + QStringLiteral("/steamapps/compatdata"));
        for (int i = 0; i < m_libraries.size(); ++i) {
            for (quint32 appId : m_libraries.at(i).appIds) {
                const QString prefix = compatdata.filePath(QString::number(appId));
                if (!QFileInfo(prefix + QStringLiteral("/pfx")).isDir()) {
                    continue;
                }
                const QString target = QDir::homePath()
                    + QStringLiteral("/.couchplay/steam-libs/%1/steamapps/compatdata/%2").arg(i).arg(appId);
                mounts.append({SandboxMount::Bind, prefix, target, {}, {}, {}});
            }
        }
    }'

    substituteInPlace src/core/GamescopeInstance.cpp \
      --replace-fail 'args << QStringLiteral("-e");' \
        'args << QStringLiteral("-e") << QStringLiteral("--mangoapp");' \
      --replace-fail 'spec.gameCommand = gameCommand;' \
        'spec.gameCommand = gameCommand;
    if (spec.gamescopeArgs.contains(QStringLiteral("--mangoapp"))
        && !spec.gameCommand.contains(QStringLiteral("-steamos3"))) {
        // Use the same SteamOS performance controls as the normal Gaming Mode launcher.
        spec.gameCommand.insert(1, QStringLiteral("-steamos3"));
    }' \
      --replace-fail 'QStringList envVars;' \
        'QStringList envVars;

    // Let nested Steam handle its volume keys, as in a full Gamescope session.
    if (config.value(QStringLiteral("launcherId")).toString() == QLatin1String("steam")) {
        envVars << QStringLiteral("STEAM_ENABLE_VOLUME_HANDLER=1");
    }

    // Hide the host cursor fallback when CouchPlay launches from Plasma.
    if (qEnvironmentVariable("XDG_CURRENT_DESKTOP") == QStringLiteral("KDE")) {
        envVars << QStringLiteral("COUCHPLAY_HIDE_HOST_CURSOR=1");
    }'
  '';

  postInstall = ''
    install -Dm755 ${./steam-session.sh} "$out/libexec/couchplay-steam-session"
    substituteInPlace "$out/libexec/couchplay-steam-session" \
      --replace-fail @out@ "$out" \
      --replace-fail @systemctl@ ${lib.getExe' pkgs.systemd "systemctl"} \
      --replace-fail @coreutils@ ${pkgs.coreutils}/bin \
      --replace-fail @kwin@ ${lib.getExe' kdePackages.kwin "kwin_wayland"} \
      --replace-fail @dbus@ ${pkgs.dbus}
    patchShebangs "$out/libexec/couchplay-steam-session"
  '';

  qtWrapperArgs = [
    "--prefix"
    "PATH"
    ":"
    runtimePath
  ];

  postFixup = ''
    wrapProgram "$out/bin/couchplay-gamemode" \
      --prefix PATH : "$out/bin:${
        lib.makeBinPath [
          kdePackages.kwin
          pkgs.dbus
        ]
      }"
  '';

  meta = {
    description = "Split-screen launcher for Linux games with isolated player sessions";
    homepage = "https://github.com/hikaps/couchplay";
    changelog = "https://github.com/hikaps/couchplay/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.gpl3Plus;
    mainProgram = "couchplay";
    platforms = [ "x86_64-linux" ];
  };
})
