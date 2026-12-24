import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.ui

PanelWindow {
    id: root

    required property var modelData
    property bool dockVisible: true
    property var requests: []
    property bool busy: false

    PopupCardStyle {
        id: palette
        containerId: "quick-hub"
    }

    screen: root.modelData
    visible: root.dockVisible && root.modelData !== null && root.requests.length > 0
    color: "transparent"
    aboveWindows: true
    focusable: visible
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0
    width: root.modelData ? root.modelData.width : 1280
    height: root.modelData ? root.modelData.height : 800

    anchors {
        top: true
        right: true
        bottom: true
        left: true
    }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "a16een-audio-sync-request"

    mask: Region {
        Region { item: card }
    }

    function parseRequests(raw) {
        try {
            const result = JSON.parse(String(raw || "{}"))
            root.requests = Array.isArray(result.requests) ? result.requests : []
        } catch (error) {
            root.requests = []
        }
    }

    function refresh() {
        if (!requestProcess.running && root.dockVisible)
            requestProcess.running = true
    }

    function act(action) {
        if (root.busy || !root.requests.length)
            return
        root.busy = true
        actionProcess.command = ["a16een-audio-sync", action, String(root.requests[0].id)]
        actionProcess.running = true
    }

    Process {
        id: requestProcess
        command: ["a16een-audio-sync", "pending"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: root.parseRequests(String(text || "{}"))
        }
    }

    Process {
        id: actionProcess
        command: ["a16een-audio-sync", "reject"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                root.busy = false
                Qt.callLater(() => root.refresh())
            }
        }
        onExited: (exitCode, exitStatus) => {
            root.busy = false
            Qt.callLater(() => root.refresh())
        }
    }

    Timer {
        interval: 1400
        repeat: true
        running: root.dockVisible
        onTriggered: root.refresh()
    }

    Item {
        id: card
        width: Math.min(342, root.width - 24)
        height: 142
        x: root.width - width - 16
        y: 16
        visible: root.requests.length > 0
        z: 1

        Rectangle {
            anchors.fill: parent
            radius: 14
            color: palette.backgroundColor
            border.width: 1
            border.color: palette.borderColor

            Column {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 8

                Row {
                    width: parent.width
                    height: 23
                    spacing: 7
                    Rectangle {
                        width: 25
                        height: 25
                        radius: 8
                        color: palette.subtleSurfaceColor
                        Text {
                            anchors.centerIn: parent
                            text: "♫"
                            color: palette.iconColor
                            font.pixelSize: 14
                        }
                    }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Text {
                            text: "AUDIO SYNC REQUEST"
                            color: palette.mutedTextColor
                            font.pixelSize: 7
                            font.weight: Font.DemiBold
                            font.letterSpacing: 0.5
                        }
                        Text {
                            text: String(root.requests[0].name || "A16EEN device")
                            color: palette.textColor
                            font.pixelSize: 9
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                    }
                    Item { width: 1; height: 1 }
                    Text {
                        text: root.requests.length > 1 ? "+" + String(root.requests.length - 1) : ""
                        color: palette.mutedTextColor
                        font.pixelSize: 8
                    }
                }

                Text {
                    width: parent.width
                    text: root.requests[0].mode === "join"
                        ? "Wants to join your shared media session."
                        : "Wants to receive synced media from this device."
                    color: palette.secondaryTextColor
                    font.pixelSize: 8
                    wrapMode: Text.Wrap
                }

                Row {
                    width: parent.width
                    height: 29
                    spacing: 7
                    Rectangle {
                        width: (parent.width - 7) / 2
                        height: 28
                        radius: 8
                        color: acceptMouse.containsMouse ? palette.actionColor : palette.subtleSurfaceColor
                        border.width: 1
                        border.color: palette.borderColor
                        Text {
                            anchors.centerIn: parent
                            text: "ACCEPT"
                            color: acceptMouse.containsMouse ? "#FFFFFF" : palette.textColor
                            font.pixelSize: 7
                            font.weight: Font.DemiBold
                        }
                        MouseArea {
                            id: acceptMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            enabled: !root.busy
                            onClicked: root.act("accept")
                        }
                    }
                    Rectangle {
                        width: (parent.width - 7) / 2
                        height: 28
                        radius: 8
                        color: declineMouse.containsMouse ? palette.hoverSurfaceColor : palette.fieldColor
                        border.width: 1
                        border.color: palette.borderColor
                        Text {
                            anchors.centerIn: parent
                            text: "DECLINE"
                            color: palette.secondaryTextColor
                            font.pixelSize: 7
                            font.weight: Font.DemiBold
                        }
                        MouseArea {
                            id: declineMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            enabled: !root.busy
                            onClicked: root.act("reject")
                        }
                    }
                }
            }
        }
    }
}
