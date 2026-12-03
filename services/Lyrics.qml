pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import "../config"

// Synced lyrics for the active player from LRCLIB (lrclib.net), looked up by
// title, artist, album and length and kept per track for the session. The
// lookup sends that track metadata to lrclib.net; `player.lyrics: false`
// turns it off.
Singleton {
    id: root

    readonly property MprisPlayer player: Players.active
    readonly property string key: player ? `${player.trackArtist}\u0001${player.trackTitle}` : ""
    property var cache: ({})
    property string state: "idle"   // idle | loading | synced | plain | none | off
    property list<var> lines: []    // [{ t: seconds, text }]
    property string plain: ""
    property string loaded: ""      // the key `lines` belong to

    // the desk's view: the wallpaper shows the line while a track with synced
    // lyrics plays, and through a pause shorter than the grace. The position
    // is read for it here, once for every screen; the player station reads
    // its own while it is open.
    readonly property bool playing: player?.isPlaying ?? false
    readonly property bool deskWanted: ShellState.deskLyrics && state === "synced" && loaded === key && lines.length > 0
    readonly property bool desk: deskWanted && (playing || grace.running)
    property real pos: 0
    readonly property int line: indexAt(pos)
    // how far the current line is sung: it fills over 86% of its time, so it
    // is full before the next one starts. Before the first line, the intro.
    readonly property real fill: {
        const t = lines[line]?.t ?? 0;
        const end = lines[line + 1]?.t ?? (player?.length ?? t);
        return Math.max(0, Math.min(1, (pos - t) / Math.max(1, (end - t) * 0.86)));
    }

    function parse(lrc: string): list<var> {
        const out = [];
        for (const raw of lrc.split("\n")) {
            const text = raw.replace(/\[[^\]]*\]/g, "").trim();
            const stamp = /\[(\d+):(\d+(?:\.\d+)?)\]/g;   // a line may carry several
            let m;
            while ((m = stamp.exec(raw)) !== null)
                out.push({ t: parseInt(m[1]) * 60 + parseFloat(m[2]), text });
        }
        return out.sort((a, b) => a.t - b.t);
    }

    function apply(entry): void {
        loaded = key;
        lines = entry.lines;
        plain = entry.plain;
        state = entry.lines.length ? "synced" : entry.plain ? "plain" : "none";
    }

    function fetch(): void {
        if (!Config.player.lyrics) {
            state = "off";
            lines = [];
            return;
        }
        if (!player || !player.trackTitle) {
            state = "idle";
            lines = [];
            return;
        }
        const k = key;
        if (cache[k]) {
            apply(cache[k]);
            return;
        }
        state = "loading";
        lines = [];
        const q = [`track_name=${encodeURIComponent(player.trackTitle)}`, `artist_name=${encodeURIComponent(player.trackArtist)}`];
        if (player.trackAlbum)
            q.push(`album_name=${encodeURIComponent(player.trackAlbum)}`);
        if (player.length > 0)
            q.push(`duration=${Math.round(player.length)}`);
        const xhr = new XMLHttpRequest();
        xhr.onreadystatechange = () => {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return;
            let entry = { lines: [], plain: "" };
            if (xhr.status === 200) {
                try {
                    const doc = JSON.parse(xhr.responseText);
                    entry = { lines: doc.syncedLyrics ? root.parse(doc.syncedLyrics) : [], plain: doc.plainLyrics ?? "" };
                } catch (e) {
                    console.warn("Lyrics: bad response:", e);
                }
            }
            const copy = Object.assign({}, root.cache);
            copy[k] = entry;
            root.cache = copy;
            if (root.key === k)
                root.apply(entry);
        };
        xhr.open("GET", "https://lrclib.net/api/get?" + q.join("&"));
        xhr.setRequestHeader("User-Agent", "x-shell (quickshell)");
        xhr.send();
    }

    // read the position now rather than at the next tick: the reads stop
    // while every screen is covered, so a band coming up would start stale
    function poll(): void {
        pos = player?.position ?? 0;
    }

    // the index of the line playing at `pos` seconds, -1 before the first
    function indexAt(pos: real): int {
        let k = -1;
        for (let i = 0; i < lines.length && lines[i].t <= pos; i++)
            k = i;
        return k;
    }

    onKeyChanged: debounce.restart()
    onPlayingChanged: playing ? grace.stop() : grace.restart()

    // reading the position costs no D-Bus call: Quickshell extrapolates it
    // from the last report, and resyncs on seeks and state changes. 30 reads
    // a second make the fill move smoothly while redrawing far less often
    // than an animation would, which runs at the screen's refresh rate.
    Timer {
        interval: 33
        running: root.deskWanted && root.playing && Covered.anyBare
        repeat: true
        triggeredOnStart: true
        onTriggered: root.poll()
    }
    Connections {
        target: root.player

        function onPostTrackChanged(): void {
            root.pos = 0;
        }
    }

    // a pause shorter than this does not take the desk lyrics down
    Timer {
        id: grace

        interval: 1200
    }

    // metadata arrives field by field; ask once it has settled
    Timer {
        id: debounce

        interval: 400
        onTriggered: root.fetch()
    }
}
