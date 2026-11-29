#!/usr/bin/env bash
set -euo pipefail

action=$1
shift
pending="${XDG_RUNTIME_DIR:?}/couchplay-session-request"

case "$action" in
    start)
        # Pass arguments to the login session without involving Steam's process tree.
        request=$(@coreutils@/mktemp "$pending.XXXXXX")
        trap '@coreutils@/rm -f "$request"' EXIT
        if (( $# )); then
            printf '%s\0' "$@" > "$request"
        fi
        @coreutils@/ln -T "$request" "$pending"
        if ! @systemctl@ --user --no-block stop gamescope-session.target; then
            @coreutils@/rm -f "$pending"
            exit 1
        fi
        ;;
    run)
        # A normal Gamescope exit has no CouchPlay request.
        [[ -f "$pending" ]] || exit 0
        request=$(@coreutils@/mktemp "$pending.XXXXXX")
        trap '@coreutils@/rm -f "$request"' EXIT
        @coreutils@/mv -T "$pending" "$request"

        unset DISPLAY WAYLAND_DISPLAY XAUTHORITY WAYLAND_SOCKET
        export XDG_SESSION_TYPE=wayland XDG_CURRENT_DESKTOP=KDE
        export COUCHPLAY_SESSION_REQUEST="$request"

        # KWin owns the display and exits with CouchPlay. SDDM then relogs into Gaming Mode.
        @dbus@/bin/dbus-run-session --config-file=@dbus@/share/dbus-1/session.conf -- \
            @kwin@ --drm --no-lockscreen --no-global-shortcuts \
            --exit-with-session '@out@/libexec/couchplay-steam-session app'
        ;;
    app)
        mapfile -d '' -t args < "${COUCHPLAY_SESSION_REQUEST:?}"
        unset COUCHPLAY_SESSION_REQUEST
        export QT_QPA_PLATFORM=wayland
        exec @out@/bin/couchplay "${args[@]}"
        ;;
esac
