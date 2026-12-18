import QtQuick
import Quickshell
import Quickshell.Io
import "../theme" as AdaptiveTheme
import qs.ui

Item {
    id: root

    property var palette: null
    property bool active: false
    property int audioPercent: 0
    property bool audioMuted: false
    property bool audioAvailable: false
    property int brightnessPercent: 0
    property bool brightnessAvailable: false
    property string wifiState: "unavailable"
    property string wifiName: "Not connected"
    property string bluetoothState: "unavailable"
    property string nightLightState: "unavailable"
    property string dndState: "unavailable"
    property string draggingSlider: ""
    property string statusMessage: "Reading system controls…"
    property bool actionBusy: false
    property var actionQueue: []
    property var currentActionArgs: []

    readonly property color textColor: root.palette && root.palette.textColor ? root.palette.textColor : "#171717"
    readonly property color secondaryColor: root.palette && root.palette.secondaryTextColor ? root.palette.secondaryTextColor : "#444444"
    readonly property color mutedColor: root.palette && root.palette.mutedTextColor ? root.palette.mutedTextColor : "#777777"
    readonly property color iconColor: root.palette && root.palette.iconColor ? root.palette.iconColor : "#1B1B1B"
    readonly property color borderColor: root.palette && root.palette.fieldBorderColor ? root.palette.fieldBorderColor : "#DADADA"
    readonly property color surfaceColor: root.palette && root.palette.fieldColor ? root.palette.fieldColor : "#F7F7F7"
    readonly property color subtleColor: root.palette && root.palette.subtleSurfaceColor ? root.palette.subtleSurfaceColor : "#F0F0F0"
    readonly property color hoverColor: root.palette && root.palette.hoverSurfaceColor ? root.palette.hoverSurfaceColor : "#EAEAEA"
    readonly property color accentColor: AdaptiveTheme.WallpaperTheme.enabled
        && AdaptiveTheme.WallpaperTheme.paletteReady
        ? AdaptiveTheme.WallpaperTheme.primary : "#C69A50"

    function normalizeState(value) {
        const state = String(value || "").trim().toLowerCase()
        if (["enabled", "on", "connected", "yes", "true"].includes(state))
            return "on"
        if (["disabled", "off", "disconnected", "no", "false"].includes(state))
            return "off"
        return "unavailable"
    }

    function parseSnapshot(raw) {
        const values = ({})
        for (const line of String(raw || "").split("\n")) {
            const index = line.indexOf("=")
            if (index > 0)
                values[line.slice(0, index).trim()] = line.slice(index + 1).trim()
        }

        const audio = String(values.audio || "")
        root.audioAvailable = /^\d+$/.test(audio)
        if (root.audioAvailable && root.draggingSlider !== "audio")
            root.audioPercent = Math.max(0, Math.min(100, Number(audio)))
        root.audioMuted = String(values.audio_muted || "0") === "1"

        const brightness = String(values.brightness || "")
        root.brightnessAvailable = /^\d+$/.test(brightness)
        if (root.brightnessAvailable && root.draggingSlider !== "brightness")
            root.brightnessPercent = Math.max(0, Math.min(100, Number(brightness)))

        root.wifiState = root.normalizeState(values.wifi)
        root.wifiName = String(values.wifi_name || "Not connected")
        root.bluetoothState = root.normalizeState(values.bluetooth)
        root.nightLightState = root.normalizeState(values.night_light)
        root.dndState = root.normalizeState(values.dnd)
        root.statusMessage = "SYSTEM CONTROLS READY"
    }

    function refresh() {
        if (!root.active || snapshotProcess.running || actionProcess.running)
            return
        snapshotProcess.running = true
    }

    function sliderValue(key) {
        return key === "audio" ? root.audioPercent : root.brightnessPercent
    }

    function sliderAvailable(key) {
        return key === "audio" ? root.audioAvailable : root.brightnessAvailable
    }

    function updateSlider(key, position, width) {
        if (!root.sliderAvailable(key) || width <= 0)
            return
        const next = Math.max(0, Math.min(100, Math.round(position / width * 100)))
        if (key === "audio")
            root.audioPercent = next
        else
            root.brightnessPercent = next
    }

    function finishSlider(key) {
        const value = root.sliderValue(key)
        root.draggingSlider = ""
        if (!root.sliderAvailable(key))
            return
        root.runAction(key === "audio"
            ? ["audio", "set", String(value)]
            : ["brightness", "set", String(value)])
    }

    function runAction(args) {
        if (!Array.isArray(args) || !args.length)
            return
        root.actionQueue = root.actionQueue.concat([args])
        root.startNextAction()
    }

    function startNextAction() {
        if (root.actionBusy || !root.actionQueue.length)
            return
        root.currentActionArgs = root.actionQueue[0]
        root.actionQueue = root.actionQueue.slice(1)
        root.actionBusy = true
        root.statusMessage = "APPLYING CHANGE…"
        actionProcess.running = true
    }

    function controlState(key) {
        switch (key) {
        case "wifi": return root.wifiState
        case "bluetooth": return root.bluetoothState
        case "night-light": return root.nightLightState
        case "dnd": return root.dndState
        default: return "unavailable"
        }
    }

    function controlTitle(key) {
        switch (key) {
        case "wifi": return "Wi-Fi"
        case "bluetooth": return "Bluetooth"
        case "night-light": return "Night Light"
        case "dnd": return "Do Not Disturb"
        default: return "System"
        }
    }

    function controlIcon(key) {
        switch (key) {
        case "wifi": return "lucide-wifi.svg"
        case "bluetooth": return "lucide-bluetooth.svg"
        case "night-light": return "lucide-moon.svg"
        case "dnd": return "lucide-bell-off.svg"
        default: return "lucide-settings.svg"
        }
    }

    function controlDescription(key) {
        switch (key) {
        case "wifi":
            return root.wifiState === "on" && root.wifiName !== "Not connected"
                ? root.wifiName : (root.wifiState === "on" ? "Connected" : "Wireless network")
        case "bluetooth":
            return root.bluetoothState === "on" ? "Radio enabled" : "Nearby devices"
        case "night-light":
            return root.nightLightState === "on" ? "Warm display tone" : "Reduce blue light"
        case "dnd":
            return root.dndState === "on" ? "Notifications muted" : "Desktop notifications"
        default: return ""
        }
    }

    function toggleControl(key) {
        if (root.controlState(key) === "unavailable")
            return
        if (key === "night-light")
            root.runAction(["night-light", "toggle"])
        else
            root.runAction([key, "toggle"])
    }

    onActiveChanged: {
        if (root.active)
            Qt.callLater(() => root.refresh())
    }

    Process {
        id: snapshotProcess
        command: ["a16een-control", "snapshot"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: root.parseSnapshot(String(text || ""))
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const error = String(text || "").trim()
                if (error.length)
                    console.warn("A16EEN System Controls snapshot:", error)
            }
        }
    }

    Process {
        id: actionProcess
        command: ["a16een-control"].concat(root.currentActionArgs || [])
        running: false
        onExited: (exitCode, exitStatus) => {
            root.actionBusy = false
            if (exitCode === 0) {
                root.statusMessage = "CHANGE APPLIED"
            } else {
                root.statusMessage = "ACTION FAILED · CHECK SERVICE"
                console.warn("A16EEN System Controls action failed:", root.currentActionArgs.join(" "))
            }
            if (root.actionQueue.length)
                Qt.callLater(() => root.startNextAction())
            else if (root.active)
                Qt.callLater(() => root.refresh())
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const error = String(text || "").trim()
                if (error.length)
                    console.warn("A16EEN System Controls action:", error)
            }
        }
    }

    Timer {
        interval: 5000
        repeat: true
        running: root.active
        onTriggered: root.refresh()
    }

    Flickable {
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: controlsColumn.implicitHeight
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: controlsColumn
            width: parent.width
            spacing: 7

            Row {
                width: parent.width
                height: 25
                spacing: 6

                Text {
                    width: parent.width - 64
                    anchors.verticalCenter: parent.verticalCenter
                    text: "LIVE SYSTEM"
                    color: root.textColor
                    font.pixelSize: 9
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.8
                }

                Rectangle {
                    width: 58
                    height: 22
                    radius: 7
                    color: refreshMouse.containsMouse ? root.hoverColor : root.surfaceColor
                    border.width: 1
                    border.color: root.borderColor
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                        anchors.centerIn: parent
                        text: "REFRESH"
                        color: root.secondaryColor
                        font.pixelSize: 7
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.4
                    }

                    MouseArea {
                        id: refreshMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        enabled: !snapshotProcess.running && !root.actionBusy
                        onClicked: root.refresh()
                    }
                }
            }

            Repeater {
                model: ["audio", "brightness"]

                delegate: Rectangle {
                    id: sliderCard
                    required property string modelData
                    readonly property string controlKey: modelData
                    readonly property int currentValue: root.sliderValue(controlKey)
                    readonly property bool available: root.sliderAvailable(controlKey)

                    width: controlsColumn.width
                    height: 81
                    radius: 12
                    color: root.subtleColor
                    border.width: 1
                    border.color: root.borderColor
                    opacity: available ? 1 : 0.62

                    Row {
                        x: 12
                        y: 9
                        width: parent.width - 24
                        height: 23
                        spacing: 7

                        Rectangle {
                            width: 23
                            height: 23
                            radius: 7
                            color: root.surfaceColor
                            border.width: 1
                            border.color: root.borderColor
                            anchors.verticalCenter: parent.verticalCenter

                            NavbarIcon {
                                anchors.centerIn: parent
                                width: 14
                                height: 14
                                iconName: sliderCard.controlKey === "audio"
                                    ? "lucide-volume-2.svg" : "lucide-sun.svg"
                                iconColor: root.iconColor
                            }
                        }

                        Column {
                            width: parent.width - 23 - 47 - 31 - parent.spacing * 3
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1
                            Text {
                                text: sliderCard.controlKey === "audio" ? "OUTPUT VOLUME" : "DISPLAY BRIGHTNESS"
                                color: root.textColor
                                font.pixelSize: 8
                                font.weight: Font.DemiBold
                                font.letterSpacing: 0.5
                            }
                            Text {
                                text: sliderCard.available
                                    ? (sliderCard.controlKey === "audio" && root.audioMuted ? "Muted" : "Drag to adjust")
                                    : "Not available on this device"
                                color: root.mutedColor
                                font.pixelSize: 7
                            }
                        }

                        Rectangle {
                            visible: sliderCard.controlKey === "audio" && root.audioAvailable
                            width: 47
                            height: 20
                            radius: 7
                            color: muteMouse.containsMouse ? root.hoverColor : root.surfaceColor
                            border.width: 1
                            border.color: root.borderColor
                            anchors.verticalCenter: parent.verticalCenter

                            Text {
                                anchors.centerIn: parent
                                text: root.audioMuted ? "UNMUTE" : "MUTE"
                                color: root.secondaryColor
                                font.pixelSize: 7
                                font.weight: Font.DemiBold
                            }
                            MouseArea {
                                id: muteMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                enabled: !root.actionBusy
                                onClicked: root.runAction(["audio", "toggle"])
                            }
                        }

                        Text {
                            width: 31
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignRight
                            text: sliderCard.available ? sliderCard.currentValue + "%" : "—"
                            color: root.textColor
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            font.tabularNumbers: true
                        }
                    }

                    Rectangle {
                        id: sliderTrack
                        x: 13
                        y: 53
                        width: parent.width - 26
                        height: 5
                        radius: 3
                        color: root.borderColor

                        Rectangle {
                            width: parent.width * sliderCard.currentValue / 100
                            height: parent.height
                            radius: 3
                            color: root.accentColor
                        }

                        Rectangle {
                            width: 13
                            height: 13
                            radius: 7
                            x: Math.max(-1, Math.min(sliderTrack.width - width + 1,
                                sliderTrack.width * sliderCard.currentValue / 100 - width / 2))
                            anchors.verticalCenter: parent.verticalCenter
                            color: "#FFFFFF"
                            border.width: 2
                            border.color: root.accentColor
                            visible: sliderCard.available
                            Behavior on x { NumberAnimation { duration: root.draggingSlider === sliderCard.controlKey ? 0 : 90 } }
                        }

                        MouseArea {
                            x: 0
                            y: -8
                            width: parent.width
                            height: 21
                            cursorShape: sliderCard.available ? Qt.PointingHandCursor : Qt.ArrowCursor
                            enabled: sliderCard.available && !root.actionBusy
                            onPressed: {
                                root.draggingSlider = sliderCard.controlKey
                                root.updateSlider(sliderCard.controlKey, mouse.x, width)
                            }
                            onPositionChanged: {
                                if (pressed)
                                    root.updateSlider(sliderCard.controlKey, mouse.x, width)
                            }
                            onReleased: root.finishSlider(sliderCard.controlKey)
                            onCanceled: root.draggingSlider = ""
                        }
                    }
                }
            }

            Grid {
                width: controlsColumn.width
                columns: 2
                rowSpacing: 7
                columnSpacing: 7

                Repeater {
                    model: ["wifi", "bluetooth", "night-light", "dnd"]

                    delegate: Rectangle {
                        id: toggleCard
                        required property string modelData
                        readonly property string controlKey: modelData
                        readonly property string state: root.controlState(controlKey)
                        readonly property bool enabledState: state === "on"

                        width: (parent.width - 7) / 2
                        height: 56
                        radius: 11
                        color: toggleMouse.containsMouse ? root.hoverColor : root.subtleColor
                        border.width: 1
                        border.color: enabledState ? root.accentColor : root.borderColor
                        opacity: state === "unavailable" ? 0.55 : 1

                        Row {
                            x: 10
                            y: 9
                            width: parent.width - 20
                            height: 19
                            spacing: 7

                            NavbarIcon {
                                width: 15
                                height: 15
                                anchors.verticalCenter: parent.verticalCenter
                                iconName: root.controlIcon(toggleCard.controlKey)
                                iconColor: root.iconColor
                            }

                            Text {
                                width: parent.width - 23
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.controlTitle(toggleCard.controlKey).toUpperCase()
                                color: root.textColor
                                font.pixelSize: 7
                                font.weight: Font.DemiBold
                                font.letterSpacing: 0.4
                                elide: Text.ElideRight
                            }
                        }

                        Text {
                            x: 10
                            y: 31
                            width: parent.width - 20
                            text: toggleCard.state === "unavailable"
                                ? "Unavailable"
                                : (toggleCard.enabledState ? "ON  ·  " : "OFF  ·  ")
                                    + root.controlDescription(toggleCard.controlKey)
                            color: toggleCard.enabledState ? root.secondaryColor : root.mutedColor
                            font.pixelSize: 7
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }

                        MouseArea {
                            id: toggleMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: toggleCard.state === "unavailable" || root.actionBusy
                                ? Qt.ArrowCursor : Qt.PointingHandCursor
                            enabled: toggleCard.state !== "unavailable" && !root.actionBusy
                            onClicked: root.toggleControl(toggleCard.controlKey)
                        }
                    }
                }
            }

            Text {
                width: parent.width
                text: root.statusMessage
                color: root.statusMessage.indexOf("FAILED") >= 0 ? "#B45B52" : root.mutedColor
                font.pixelSize: 7
                font.weight: Font.Medium
                font.letterSpacing: 0.3
                elide: Text.ElideRight
            }
        }
    }
}
