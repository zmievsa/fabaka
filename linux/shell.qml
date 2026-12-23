import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import Quickshell.Io

ShellRoot {
    id: root
    property var windows: []
    property int selected: 0
    property var display: null
    property int availableHeight: 800
    property string promoted: ""
    property var quitTray: null
    readonly property int delay: Math.min(300, Math.max(0, Number(Quickshell.env("FABAKA_DELAY_MS")) || 0))
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (/^(activewindowv2|openwindow|closewindow|fullscreen|movewindowv2|windowtitlev2)$/.test(event.name))
                refresh.restart()
        }
    }
    Timer { id: refresh; interval: 8; onTriggered: Hyprland.refreshToplevels() }
    Timer { id: promotion; interval: 150; onTriggered: root.promoted = "" }
    Timer { id: wait; interval: root.delay; onTriggered: panel.visible = root.windows.length > 0 }

    function rank(w) {
        if (w.address === promoted) return -1
        return w.focusHistoryID >= 0 ? w.focusHistoryID : 999999
    }
    function norm(s) { return String(s || "").toLowerCase().replace(/[^a-z0-9]/g,"") }
    function appKeys(s) {
        const raw = String(s || "").toLowerCase().trim()
        if (!raw) return []
        const parts = raw.split(".").filter(Boolean)
        const out = [norm(raw)]
        const last = parts[parts.length - 1]
        if (last && !/^(desktop|app|client|gui|bin|exe|application)$/.test(last))
            out.push(norm(last))
        if (parts.length >= 2)
            out.push(norm(parts.slice(-2).join("")))
        return out.filter(Boolean)
    }
    function matchTray(w,t) {
        const winKeys = new Set([
            ...appKeys(w["class"]),
            ...appKeys(w.initialClass),
            ...appKeys(w.name)
        ])
        const tooltip = String(t.tooltipTitle || "").replace(/\s*\([^)]*\)\s*$/, "")
        return [...appKeys(t.id), ...appKeys(t.title), ...appKeys(tooltip)].some(k => winKeys.has(k))
    }
    function snapshot() {
        const clients = Hyprland.toplevels.values.map(t => t.lastIpcObject)
        // Hyprland temporarily disables input to windows behind a fullscreen client.
        const fullscreen = new Set(clients.filter(w => w?.mapped && w.fullscreen && w.workspace)
            .map(w => w.workspace.id))
        const rows = clients
            .filter(w => w && w.mapped && w.address
                && (w.acceptsInput !== false || fullscreen.has(w.workspace?.id))
                && (!w.hidden || w.grouped?.length || w.workspace?.name === "special:minimized")
                && !/^(fathom|video\.fathom\.electron|com\.mcafee\.mcafeesafarihost)$/i.test(w["class"]))
            .sort((a,b) => rank(a) - rank(b))
            .map(w => {
                const app = w["class"] || w.initialClass || "Window"
                const entry = DesktopEntries.heuristicLookup(app) || DesktopEntries.heuristicLookup(w.initialClass || app)
                return Object.assign({},w,{ name: entry?.name || app.split(".").pop(),
                    icon: Quickshell.iconPath(entry?.icon || app,true) || Quickshell.iconPath("application-x-executable"),
                    minimized: w.workspace?.name === "special:minimized"})
            })
        return rows
    }
    function step(delta) {
        if (!windows.length) {
            const rows = snapshot()
            if (!rows.length) return
            const mon = Hyprland.activeToplevel?.monitor || Hyprland.focusedMonitor
            display = Quickshell.screens.find(s => s.name === mon?.name) || Quickshell.screens[0]
            const reserved = mon?.lastIpcObject?.reserved || [0,0,0,0]
            availableHeight = display.height - reserved[1] - reserved[3]
            // Quickshell may still be waiting for its first active-window event after login.
            const current = promoted || Hyprland.activeToplevel?.lastIpcObject?.address
                || (rows[0].focusHistoryID === 0 ? rows[0].address : "")
            selected = delta < 0 ? rows.length-1 : (current && rows[0].address === current ? Math.min(1,rows.length-1) : 0)
            windows = rows
            if (delay > 0) wait.restart()
            else panel.visible = true
        } else {
            wait.stop()
            selected = (selected + delta + windows.length) % windows.length
            panel.visible = true
        }
        list.positionViewAtIndex(selected, ListView.Contain)
    }
    function cancel() {
        wait.stop()
        panel.visible = false
        windows = []
    }
    function accept() {
        const w = windows[selected]
        if (!w) return
        cancel()
        if (!/^0x[0-9a-f]+$/i.test(w.address)) return
        promoted = w.address
        promotion.restart()
        Quickshell.execDetached(["hyprctl","eval","o.fabaka_focus('" + w.address + "')"])
    }

    // Quit terminates the application process (SIGTERM), matching macOS Cmd+Q.
    // When a matching system-tray Quit menu exists, trigger it first and still
    // fall back to SIGTERM if the menu fails or the process stays alive.
    QsMenuOpener { id: quitMenu; menu: root.quitTray?.menu || null }
    Timer {
        id: quitCheck
        property int attempts: 0
        property int pid: 0
        property var fallback: []
        interval: 40; repeat: true
        onTriggered: {
            const item = quitMenu.children.values.find(m => /^(quit|exit|выход|выйти)(\s|$)/i.test(m.text.replace(/&/g,"")) && m.enabled)
            if (item) {
                item.triggered()
                if (pid > 1)
                    Quickshell.execDetached(["sh", "-c", 'sleep 0.5; kill -0 "$1" 2>/dev/null && kill -TERM "$1" 2>/dev/null || true', "_", String(pid)])
            } else if (++attempts < 8) {
                return
            } else {
                root.terminateApp(pid, fallback)
            }
            stop()
            root.quitTray = null
            pid = 0
            fallback = []
        }
    }
    function closeRows(rows) {
        for (const r of rows) {
            const t = Hyprland.toplevels.values.find(tl => tl.lastIpcObject?.address === r.address && tl.lastIpcObject?.pid === r.pid)
            if (t?.wayland) t.wayland.close()
            else if (/^0x[0-9a-f]+$/i.test(r.address || ""))
                Quickshell.execDetached(["hyprctl", "dispatch", "closewindow", "address:" + r.address])
        }
    }
    function terminateApp(pid, rows) {
        if (pid > 1) Quickshell.execDetached(["kill", "-TERM", String(pid)])
        else closeRows(rows)
    }
    function removeSelected(quit) {
        const w = windows[selected]
        if (!w) return
        const rows = windows.filter(r => r === w || (quit && w.pid > 0 && r.pid === w.pid))
        if (quit) {
            if (quitCheck.running) {
                const pendingPid = quitCheck.pid
                const pendingRows = quitCheck.fallback
                quitCheck.stop()
                quitTray = null
                quitCheck.pid = 0
                quitCheck.fallback = []
                terminateApp(pendingPid, pendingRows)
            }
            const tray = SystemTray.items.values.find(t => matchTray(w,t))
            if (tray && tray.hasMenu) {
                quitTray = tray
                quitCheck.pid = w.pid > 0 ? w.pid : 0
                quitCheck.fallback = rows
                quitCheck.attempts = 0
                quitCheck.start()
            } else {
                terminateApp(w.pid, rows)
            }
        } else {
            closeRows(rows)
        }
        windows = windows.filter(r => !rows.includes(r))
        if (!windows.length) cancel()
        else {
            selected = Math.min(selected,windows.length-1)
            list.positionViewAtIndex(selected,ListView.Contain)
        }
    }
    GlobalShortcut { appid: "fabaka"; name: "next"; onPressed: root.step(1) }
    GlobalShortcut { appid: "fabaka"; name: "prev"; onPressed: root.step(-1) }
    GlobalShortcut { appid: "fabaka"; name: "commit"; onPressed: root.accept() }
    GlobalShortcut { appid: "fabaka"; name: "close"; onPressed: root.removeSelected(false) }
    GlobalShortcut { appid: "fabaka"; name: "quit"; onPressed: root.removeSelected(true) }
    IpcHandler {
        target: "switcher"
        function cancel(): void { root.cancel() }
        function close(): void { root.removeSelected(false) }
        function quit(): void { root.removeSelected(true) }
        function state(): string {
            return JSON.stringify([root.selected,root.windows.map(w=>[w.name,w.workspace?.name,w.focusHistoryID]),panel.visible,list.count])
        }
    }

    PanelWindow {
        id: panel
        screen: root.display || Quickshell.screens[0]
        visible: false
        implicitWidth: Math.min(640,screen.width-16)
        implicitHeight: Math.min(40 * root.windows.length + 16,root.availableHeight * 0.8)
        exclusionMode: ExclusionMode.Normal
        color: "transparent"
        WlrLayershell.namespace: "fabaka"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        Rectangle {
            anchors.fill: parent
            color: "#e62a2a2e"; radius: 14; border.color: "#30ffffff"
            focus: true
            Keys.onReleased: e => {
                if (e.key === Qt.Key_Alt && !e.isAutoRepeat) root.accept()
            }
            Keys.onPressed: e => {
                e.accepted = true
                switch (e.key) {
                case Qt.Key_Escape: root.cancel(); break
                case Qt.Key_Return: case Qt.Key_Enter: root.accept(); break
                case Qt.Key_Left: case Qt.Key_Up: case Qt.Key_Backtab: root.step(-1); break
                case Qt.Key_Right: case Qt.Key_Down: root.step(1); break
                case Qt.Key_Tab: root.step(e.modifiers & Qt.ShiftModifier ? -1 : 1); break
                case Qt.Key_W: case 0x426: case 0x446: if (!e.isAutoRepeat) root.removeSelected(false); break
                case Qt.Key_Q: case 0x419: case 0x439: if (!e.isAutoRepeat) root.removeSelected(true); break
                }
            }
            ListView {
                id: list
                anchors.fill: parent; anchors.margins: 8
                clip: true; boundsBehavior: Flickable.StopAtBounds
                model: root.windows
                currentIndex: root.selected
                highlightMoveDuration: 0; highlightResizeDuration: 0
                delegate: Item {
                    id: row
                    required property int index
                    required property var modelData
                    readonly property bool chosen: index === root.selected
                    readonly property bool dim: !!(modelData.minimized || modelData.hidden)
                    readonly property color secondary: chosen ? "#ccffffff" : "#99ebebf5"
                    width: ListView.view.width; height: 40
                    Rectangle {
                        anchors.fill: parent; anchors.topMargin: 1; anchors.bottomMargin: 1
                        radius: 8; color: "#d90a84ff"; visible: row.chosen
                    }
                    Image {
                        x: 8; y: 6; width: 28; height: 28; sourceSize: Qt.size(56,56)
                        source: row.modelData.icon || ""; opacity: row.dim ? 0.5 : 1
                    }
                    Text {
                        id: app
                        anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth,160); elide: Text.ElideRight
                        text: row.modelData.name
                        textFormat: Text.PlainText; font.family: "Adwaita Sans"; font.pixelSize: 11; color: row.secondary
                    }
                    Text {
                        id: status
                        anchors.right: app.left; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                        text: row.modelData.minimized ? "⊟" : row.modelData.hidden ? "◌" : ""
                        color: row.secondary; font.pixelSize: 14
                    }
                    Text {
                        x: 46; anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(0,status.x-x-(row.dim ? 8 : 0))
                        text: row.modelData.title || row.modelData.name; textFormat: Text.PlainText
                        font.family: "Adwaita Sans"; font.pixelSize: 13; font.weight: Font.Medium
                        color: row.chosen ? "white" : row.dim ? row.secondary : "#f4f4f8"
                        elide: Text.ElideRight
                    }
                    MouseArea {
                        anchors.fill: parent
                        onPressed: { root.selected = row.index; root.accept() }
                    }
                }
            }
        }
    }
}
