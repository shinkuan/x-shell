import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../config"
import "../../services"

// The wallpaper is drawn, not loaded: paper or ink, a field of crosses, a
// ruled left rail, the activity letter and real host data in the corners.
// It only moves when the workspace changes; idle, it is a still frame.
Scope {
    id: root

    required property ShellScreen screen

    PanelWindow {
        screen: root.screen
        WlrLayershell.namespace: "x-shell-wall"
        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        color: Tokens.bg
        mask: Region {}

        WallContent {
            id: content

            anchors.fill: parent
            screen: root.screen
            lyrics: false
        }
    }

    // The desk lyrics move all the while a track plays, so they get a surface
    // of their own, just over the wallpaper and under every window: then only
    // this band is redrawn and recomposited, never the whole screen. It spans
    // the rule's timeline above the band (from 6 px over the rule) down to
    // the band's foot, and from the rail to the clock.
    PanelWindow {
        screen: root.screen
        visible: ShellState.deskLyrics
        WlrLayershell.namespace: "x-shell-lyrics"
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        anchors {
            left: true
            bottom: true
        }
        margins {
            left: content.railX
            bottom: content.height - content.ruleY - 152
        }
        implicitWidth: Math.max(1, content.bandEnd - content.railX)
        implicitHeight: 158
        color: "transparent"
        mask: Region {}

        // the wallpaper's coordinates, so the band lines up with its rule
        Item {
            x: -content.railX
            y: 6 - content.ruleY

            DeskLyrics {
                railX: content.railX
                ruleY: content.ruleY
                end: content.bandEnd
                bare: content.bare
            }
        }
    }
}
