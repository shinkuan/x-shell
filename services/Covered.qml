pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland

// The workspaces whose wallpaper is hidden: a tiled window, or a fullscreen
// one, fills them. Floating windows leave the desktop showing. A window's
// floating state is only in its IPC object, which Quickshell refreshes on
// request, so the toplevels are re-read after each event that can change it
// — only while the desk lyrics, the one reader, are on.
Singleton {
    id: root

    readonly property bool watch: ShellState.deskLyrics
    // workspace id -> true
    readonly property var ids: {
        const out = {};
        for (const t of Hyprland.toplevels.values) {
            const ipc = t.lastIpcObject;
            // a window opened since the last refresh has no IPC object yet
            if (!ipc?.address || ipc.hidden || !ipc.mapped)
                continue;
            if (ipc.floating && !ipc.fullscreen)
                continue;
            const id = t.workspace?.id ?? ipc.workspace?.id;
            if (id !== undefined)
                out[id] = true;
        }
        return out;
    }
    // some screen shows its wallpaper
    readonly property bool anyBare: Hyprland.monitors.values.some(m => !root.ids[m.activeWorkspace?.id ?? -1])

    function covers(id: int): bool {
        return !!ids[id];
    }

    onWatchChanged: if (watch) refresh.restart()
    Component.onCompleted: if (watch) refresh.restart()

    Connections {
        target: Hyprland
        enabled: root.watch

        function onRawEvent(event): void {
            if (["openwindow", "closewindow", "movewindowv2", "changefloatingmode", "fullscreen", "minimized", "togglegroup"].includes(event.name))
                refresh.restart();
        }
    }

    // events come in bursts (a window opening re-tiles the rest); read once
    Timer {
        id: refresh

        interval: 80
        onTriggered: Hyprland.refreshToplevels()
    }
}
