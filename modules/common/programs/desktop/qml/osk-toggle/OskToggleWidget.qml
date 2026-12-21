import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Modules.Plugins
import qs.Widgets

// Bar pill for the Axidev OSK on-screen keyboard (killua handheld).
// Click toggles via `axidev-osk-ctl` (killua/axidev-osk/, on PATH from
// home.packages); the icon colour follows `axidev-osk-ctl status`
// (off | shown | hidden), polled every second so hides from the keyboard's
// own ✕ key are picked up too.
PluginComponent {
    id: root

    readonly property string ctl: "axidev-osk-ctl"
    property string kbdState: "off"

    // Accent only while the keyboard is on screen; hidden/off look like a normal icon.
    readonly property color iconColor: kbdState === "shown" ? Theme.primary : Theme.surfaceText
    readonly property string iconName: "keyboard"

    Process {
        id: statusProc
        command: [root.ctl, "status"]
        running: false
        stdout: SplitParser {
            onRead: data => root.kbdState = data.trim()
        }
    }

    Process {
        id: toggleProc
        command: [root.ctl, "toggle"]
        running: false
        // The keyboard needs a moment to start / map before status is accurate.
        onExited: refreshSoon.restart()
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!statusProc.running) statusProc.running = true
    }

    Timer {
        id: refreshSoon
        interval: 1500
        onTriggered: if (!statusProc.running) statusProc.running = true
    }

    pillClickAction: function () {
        if (!toggleProc.running)
            toggleProc.running = true;
    }

    horizontalBarPill: Component {
        DankIcon {
            name: root.iconName
            size: Theme.iconSize - 6
            color: root.iconColor
        }
    }

    verticalBarPill: Component {
        DankIcon {
            name: root.iconName
            size: Theme.iconSize - 6
            color: root.iconColor
        }
    }
}
