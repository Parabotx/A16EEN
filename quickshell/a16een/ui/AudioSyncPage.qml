import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    anchors.fill: parent

    property var palette: null
    property bool active: false
    property var peers: []
    property var outgoingRequests: []
    property var devices: []
    property var localSession: ({})
    property var following: null
    property string statusMessage: ""
    property string mode: "share"
    property bool busy: false
    property bool discovering: false
    property bool hasScanned: false
    property string discoveryMessage: ""
    property string manualAddress: ""
    property var localAddresses: []
    property var networkInterfaces: []
    property int localPort: 43817
    property int lastDiscoverAt: 0

    readonly property color textColor: root.palette && root.palette.textColor ? root.palette.textColor : "#191919"
    readonly property color secondaryColor: root.palette && root.palette.secondaryTextColor ? root.palette.secondaryTextColor : "#4B4B4B"
    readonly property color mutedColor: root.palette && root.palette.mutedTextColor ? root.palette.mutedTextColor : "#808080"
    readonly property color iconColor: root.palette && root.palette.iconColor ? root.palette.iconColor : "#252525"
    readonly property color borderColor: root.palette && root.palette.fieldBorderColor ? root.palette.fieldBorderColor : "#DADADA"
    readonly property color surfaceColor: root.palette && root.palette.fieldColor ? root.palette.fieldColor : "#F7F7F7"
    readonly property color subtleColor: root.palette && root.palette.subtleSurfaceColor ? root.palette.subtleSurfaceColor : "#F0F0F0"
    readonly property color hoverColor: root.palette && root.palette.hoverSurfaceColor ? root.palette.hoverSurfaceColor : "#EAEAEA"
    readonly property color accentColor: root.palette && root.palette.actionColor ? root.palette.actionColor : "#C69A50"
    readonly property var unpairedDevices: root.devices.filter(device => device.sharing === true && !device.paired)
    readonly property var availableShares: root.devices.filter(device => device.sharing === true)
    readonly property string sessionTitle: root.following
        ? String(root.following.title || root.following.host_name || "Shared media")
        : (root.localSession && root.localSession.active
            ? String(root.localSession.title || "Shared media") : "Nothing shared")

    function parseJson(raw, fallback) {
        try {
            const data = JSON.parse(String(raw || "{}"))
            return data && typeof data === "object" ? data : fallback
        } catch (error) {
            return fallback
        }
    }

    function refreshStatus() {
        if (!statusProcess.running)
            statusProcess.running = true
    }

    function refreshDevices() {
        if (discoverProcess.running)
            return
        root.discovering = true
        root.discoveryMessage = ""
        discoverProcess.running = true
    }

    function setMode(value) {
        if (value !== "share" && value !== "join")
            return
        root.mode = value
        if (value === "join" && !root.hasScanned)
            root.refreshDevices()
    }

    function runAction(args) {
        if (root.busy || actionProcess.running)
            return
        root.busy = true
        root.statusMessage = ""
        actionProcess.command = ["a16een-audio-sync"].concat(args)
        actionProcess.running = true
    }

    function requestDevice(device) {
        root.runAction([
            "request", String(device.id), String(device.ip), String(device.port),
            String(device.name || "A16EEN device"), "join"
        ])
    }

    function joinAddress() {
        const address = String(root.manualAddress || "").trim()
        if (!address.length) {
            root.statusMessage = "Enter the IP address of the device that is sharing."
            return
        }
        root.runAction(["join-ip", address])
    }

    function outgoingFor(deviceId) {
        return root.outgoingRequests.find(item => String(item.peer_id) === String(deviceId)) || null
    }

    function forgetDevice(peer) {
        root.runAction(["forget", String(peer.id)])
    }

    function setPeerVolume(peerId, percent) {
        root.runAction(["volume", String(peerId), String(Math.max(0, Math.min(100, Math.round(percent))))])
    }

    onActiveChanged: {
        if (root.active)
            root.refreshStatus()
    }

    Process {
        id: statusProcess
        command: ["a16een-audio-sync", "status"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                const result = root.parseJson(String(text || "{}"), ({}))
                if (result.ok) {
                    const previousRequests = root.outgoingRequests.slice()
                    root.peers = Array.isArray(result.peers) ? result.peers : []
                    root.outgoingRequests = Array.isArray(result.outgoing) ? result.outgoing : []
                    root.localAddresses = result.device && Array.isArray(result.device.addresses)
                        ? result.device.addresses : []
                    root.networkInterfaces = result.device && Array.isArray(result.device.interfaces)
                        ? result.device.interfaces : []
                    root.localPort = Number(result.device && result.device.port ? result.device.port : 43817)
                    root.localSession = result.session || ({})
                    root.following = result.following || null
                    const rejected = root.outgoingRequests.find(item => item.status === "rejected")
                    if (rejected)
                        root.statusMessage = "Request declined by " + String(rejected.name || "device")
                    else {
                        const nowPending = root.outgoingRequests.map(item => String(item.peer_id))
                        const pairedRequest = previousRequests.find(item =>
                            !nowPending.includes(String(item.peer_id))
                            && root.peers.some(peer => String(peer.id) === String(item.peer_id)))
                        if (pairedRequest)
                            root.statusMessage = "Connected to " + String(pairedRequest.name || "device")
                    }
                }
            }
        }
    }

    Process {
        id: discoverProcess
        command: ["a16een-audio-sync", "discover"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                const result = root.parseJson(String(text || "{}"), ({}))
                root.discovering = false
                root.hasScanned = true
                root.lastDiscoverAt = Date.now()
                if (result.ok) {
                    root.devices = Array.isArray(result.devices) ? result.devices : []
                    root.discoveryMessage = root.availableShares.length
                        ? String(root.availableShares.length) + " active share(s) found."
                        : "No active shares. Start Share on the other device, then refresh here."
                } else {
                    root.discoveryMessage = String(result.error || "Network scan failed.")
                }
            }
        }
        onExited: (exitCode, exitStatus) => {
            root.discovering = false
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const detail = String(text || "").trim()
                if (detail.length) {
                    root.discovering = false
                    root.discoveryMessage = detail
                }
            }
        }
    }

    Process {
        id: actionProcess
        command: ["a16een-audio-sync", "status"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                const result = root.parseJson(String(text || "{}"), ({}))
                root.busy = false
                root.statusMessage = String(result.message || result.error || (result.ok ? "Updated" : "Action failed"))
                Qt.callLater(() => {
                    root.refreshStatus()
                })
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const detail = String(text || "").trim()
                if (detail.length)
                    root.statusMessage = detail
            }
        }
        onExited: (exitCode, exitStatus) => {
            root.busy = false
        }
    }

    Timer {
        // Keep pairing and playback state current without repeatedly rescanning the LAN.
        interval: 2200
        repeat: true
        running: root.active
        onTriggered: root.refreshStatus()
    }

    Flickable {
        id: pageFlick
        anchors.fill: parent
        contentWidth: pageFlick.width
        contentHeight: Math.max(pageFlick.height, contentColumn.implicitHeight)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick

        Column {
            id: contentColumn
            width: pageFlick.width
            height: implicitHeight
            spacing: 9

            Row {
                width: parent.width
                height: 31
                spacing: 6

                Rectangle {
                    width: (parent.width - 6) / 2
                    height: 30
                    radius: 9
                    color: root.mode === "share" ? root.accentColor : root.surfaceColor
                    border.width: 1
                    border.color: root.borderColor
                    Text {
                        anchors.centerIn: parent
                        text: "SHARE"
                        color: root.mode === "share" ? "#FFFFFF" : root.textColor
                        font.pixelSize: 8
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.4
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.setMode("share")
                    }
                }

                Rectangle {
                    width: (parent.width - 6) / 2
                    height: 30
                    radius: 9
                    color: root.mode === "join" ? root.accentColor : root.surfaceColor
                    border.width: 1
                    border.color: root.borderColor
                    Text {
                        anchors.centerIn: parent
                        text: "JOIN"
                        color: root.mode === "join" ? "#FFFFFF" : root.textColor
                        font.pixelSize: 8
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.4
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.setMode("join")
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: root.mode === "join" ? 174
                    : ((root.localSession && root.localSession.active) ? 82 : 156)
                radius: 14
                color: root.subtleColor
                border.width: 1
                border.color: root.borderColor

                Column {
                    anchors.fill: parent
                    anchors.margins: 13
                    spacing: 8

                    Column {
                        width: parent.width
                        visible: root.mode === "share" && !(root.localSession && root.localSession.active)
                        spacing: 6

                        Rectangle {
                            width: 38
                            height: 38
                            radius: 12
                            anchors.horizontalCenter: parent.horizontalCenter
                            color: root.surfaceColor
                            border.width: 1
                            border.color: root.borderColor
                            Text {
                                anchors.centerIn: parent
                                text: "♫"
                                color: root.iconColor
                                font.pixelSize: 20
                            }
                        }

                        Text {
                            width: parent.width
                            text: "Ready to share"
                            color: root.textColor
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            horizontalAlignment: Text.AlignHCenter
                        }

                        Text {
                            width: parent.width
                            text: "Start sharing the media currently playing in MPV."
                            color: root.secondaryColor
                            font.pixelSize: 8
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap
                        }

                        Rectangle {
                            width: parent.width
                            height: 39
                            radius: 10
                            color: shareButtonMouse.containsMouse ? Qt.darker(root.accentColor, 1.06) : root.accentColor
                            Text {
                                anchors.centerIn: parent
                                text: root.busy ? "STARTING…" : "SHARE"
                                color: "#FFFFFF"
                                font.pixelSize: 9
                                font.weight: Font.DemiBold
                                font.letterSpacing: 0.8
                            }
                            MouseArea {
                                id: shareButtonMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                enabled: !root.busy && !root.following
                                onClicked: root.runAction(["share-current"])
                            }
                        }
                    }

                    Column {
                        width: parent.width
                        visible: root.mode === "share" && !!(root.localSession && root.localSession.active)
                        spacing: 6

                        Row {
                            width: parent.width
                            spacing: 7
                            Rectangle {
                                width: 7
                                height: 7
                                radius: 4
                                anchors.verticalCenter: parent.verticalCenter
                                color: "#4DAA79"
                            }
                            Text {
                                text: "LIVE SHARE"
                                color: root.accentColor
                                font.pixelSize: 8
                                font.weight: Font.DemiBold
                                font.letterSpacing: 0.7
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Item { width: 1; height: 1 }
                            Text {
                                text: root.sessionTitle
                                color: root.textColor
                                font.pixelSize: 8
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        Text {
                            width: parent.width
                            text: "Your media is ready for other A16EEN devices to join."
                            color: root.secondaryColor
                            font.pixelSize: 8
                            wrapMode: Text.Wrap
                        }

                    }

                    Column {
                        width: parent.width
                        visible: root.mode === "join"
                        spacing: 7

                        Row {
                            width: parent.width
                            spacing: 7
                            Rectangle {
                                width: 34
                                height: 34
                                radius: 11
                                color: root.surfaceColor
                                border.width: 1
                                border.color: root.borderColor
                                Text {
                                    anchors.centerIn: parent
                                    text: "↗"
                                    color: root.iconColor
                                    font.pixelSize: 18
                                }
                            }
                            Column {
                                width: parent.width - 44
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 2
                                Text {
                                    text: "Join a share"
                                    color: root.textColor
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                }
                                Text {
                                    width: parent.width
                                    text: "Find a live device or enter its IP address."
                                    color: root.secondaryColor
                                    font.pixelSize: 7
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        Row {
                            width: parent.width
                            height: 29
                            spacing: 6
                            Rectangle {
                                width: parent.width - 77
                                height: 29
                                radius: 8
                                color: root.surfaceColor
                                border.width: 1
                                border.color: root.borderColor
                                Text {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 9
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Host IP or IP:port"
                                    color: root.mutedColor
                                    font.pixelSize: 8
                                    visible: ipInput.text.length === 0
                                }
                                TextInput {
                                    id: ipInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 9
                                    anchors.rightMargin: 8
                                    verticalAlignment: TextInput.AlignVCenter
                                    text: root.manualAddress
                                    color: root.textColor
                                    selectionColor: root.accentColor
                                    selectedTextColor: "#FFFFFF"
                                    font.pixelSize: 8
                                    selectByMouse: true
                                    inputMethodHints: Qt.ImhNoPredictiveText
                                    onTextChanged: root.manualAddress = text
                                    Keys.onReturnPressed: root.joinAddress()
                                    Keys.onEnterPressed: root.joinAddress()
                                }
                            }
                            Rectangle {
                                width: 71
                                height: 29
                                radius: 8
                                color: joinIpMouse.containsMouse ? root.hoverColor : root.surfaceColor
                                border.width: 1
                                border.color: root.borderColor
                                Text {
                                    anchors.centerIn: parent
                                    text: root.busy ? "CONNECTING…" : "JOIN IP"
                                    color: root.textColor
                                    font.pixelSize: 7
                                    font.weight: Font.DemiBold
                                }
                                MouseArea {
                                    id: joinIpMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    enabled: !root.busy
                                    onClicked: root.joinAddress()
                                }
                            }
                        }

                        Rectangle {
                            width: parent.width
                            height: 31
                            radius: 8
                            color: scanButtonMouse.containsMouse ? root.hoverColor : root.surfaceColor
                            border.width: 1
                            border.color: root.borderColor
                            Text {
                                anchors.centerIn: parent
                                text: root.discovering ? "SCANNING FOR SHARES…" : "↻  REFRESH NEARBY SHARES"
                                color: root.textColor
                                font.pixelSize: 7
                                font.weight: Font.DemiBold
                                letterSpacing: 0.3
                            }
                            MouseArea {
                                id: scanButtonMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                enabled: !root.discovering
                                onClicked: root.refreshDevices()
                            }
                        }
                    }
                }
            }

            Row {
                width: parent.width
                height: 17
                spacing: 5
                visible: root.mode === "share" && !!(root.localSession && root.localSession.active)
                Text {
                    text: "CONNECTED DEVICES"
                    color: root.textColor
                    font.pixelSize: 8
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.5
                    anchors.verticalCenter: parent.verticalCenter
                }
                Item { width: 1; height: 1 }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: String(root.peers.length) + " paired"
                    color: root.mutedColor
                    font.pixelSize: 7
                }
                Item { width: 1; height: 1 }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "↻"
                    color: root.secondaryColor
                    font.pixelSize: 13
                }
                MouseArea {
                    anchors.right: parent.right
                    width: 30
                    height: parent.height
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.refreshStatus()
                }
            }

            Column {
                width: parent.width
                spacing: 5
                visible: root.mode === "share" && !!(root.localSession && root.localSession.active)

                Repeater {
                    model: root.peers
                    delegate: Rectangle {
                        id: peerRow
                        required property var modelData
                        property real previewVolume: Number(modelData.volume || 0)
                        property bool volumeDragging: false
                        onModelDataChanged: {
                            if (!volumeDragging)
                                previewVolume = Number(modelData.volume || 0)
                        }
                        width: parent.width
                        height: modelData.role === "controller" ? 69 : 49
                        radius: 10
                        color: root.surfaceColor
                        border.width: 1
                        border.color: root.borderColor

                        Column {
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 5

                            Row {
                                width: parent.width
                                height: 17
                                spacing: 6
                                Rectangle {
                                    width: 6
                                    height: 6
                                    radius: 3
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: peerRow.modelData.online ? "#53A77B" : root.mutedColor
                                }
                                Text {
                                    width: parent.width - 55
                                    text: String(peerRow.modelData.name || "A16EEN device")
                                    color: root.textColor
                                    font.pixelSize: 8
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    width: 42
                                    text: peerRow.modelData.role === "controller" ? String(peerRow.modelData.volume) + "%" : "PAIRED"
                                    color: root.mutedColor
                                    font.pixelSize: 7
                                    horizontalAlignment: Text.AlignRight
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    text: "×"
                                    color: root.mutedColor
                                    font.pixelSize: 13
                                    anchors.verticalCenter: parent.verticalCenter
                                    MouseArea {
                                        anchors.fill: parent
                                        anchors.margins: -5
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.forgetDevice(peerRow.modelData)
                                    }
                                }
                            }

                            Row {
                                width: parent.width
                                height: 24
                                visible: peerRow.modelData.role === "controller"
                                spacing: 7

                                Text {
                                    text: "VOLUME"
                                    color: root.mutedColor
                                    font.pixelSize: 6
                                    font.weight: Font.DemiBold
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Rectangle {
                                    id: volumeTrack
                                    width: parent.width - 65
                                    height: 5
                                    radius: 3
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: root.borderColor

                                    Rectangle {
                                        width: volumeTrack.width * Math.max(0, Math.min(100, peerRow.previewVolume)) / 100
                                        height: parent.height
                                        radius: 3
                                        color: root.accentColor
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        anchors.margins: -8
                                        cursorShape: Qt.PointingHandCursor
                                        enabled: peerRow.modelData.online && !root.busy
                                        function updateValue(mouse) {
                                            const inset = (width - volumeTrack.width) / 2
                                            peerRow.previewVolume = Math.round(100 * Math.max(0,
                                                Math.min(1, (mouse.x - inset) / volumeTrack.width)))
                                        }
                                        onPressed: mouse => {
                                            peerRow.volumeDragging = true
                                            updateValue(mouse)
                                        }
                                        onPositionChanged: mouse => {
                                            if (pressed)
                                                updateValue(mouse)
                                        }
                                        onReleased: {
                                            peerRow.volumeDragging = false
                                            root.setPeerVolume(peerRow.modelData.id, peerRow.previewVolume)
                                        }
                                        onCanceled: peerRow.volumeDragging = false
                                    }
                                }

                                Text {
                                    width: 24
                                    text: peerRow.modelData.online
                                        ? String(peerRow.volumeDragging ? peerRow.previewVolume : peerRow.modelData.volume) + "%"
                                        : "—"
                                    color: root.secondaryColor
                                    font.pixelSize: 7
                                    horizontalAlignment: Text.AlignRight
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            Text {
                                visible: peerRow.modelData.role === "receiver"
                                text: "This device allowed remote volume control"
                                color: root.mutedColor
                                font.pixelSize: 6
                            }
                        }
                    }
                }

                Text {
                    visible: root.mode === "share" && !!(root.localSession && root.localSession.active) && root.peers.length === 0
                    width: parent.width
                    text: "No device connected"
                    color: root.mutedColor
                    font.pixelSize: 8
                }
            }

            Rectangle {
                visible: root.mode === "share" && !!(root.localSession && root.localSession.active)
                width: parent.width
                height: Math.max(54, addressColumn.implicitHeight + 18)
                radius: 10
                color: root.subtleColor
                border.width: 1
                border.color: root.borderColor

                Column {
                    id: addressColumn
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 4
                    Text {
                        text: "SHARE ADDRESS"
                        color: root.mutedColor
                        font.pixelSize: 7
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.6
                    }
                    Text {
                        width: parent.width
                        text: root.networkInterfaces.length
                            ? root.networkInterfaces.map(entry => String(entry.name || "LAN") + "  " + String(entry.ip || "") + ":" + root.localPort).join("\n")
                            : (root.localAddresses.length
                                ? root.localAddresses.map(address => address + ":" + root.localPort).join("\n")
                                : "No private IPv4 address detected")
                        color: root.textColor
                        font.pixelSize: 8
                        font.weight: Font.DemiBold
                        wrapMode: Text.Wrap
                    }
                }
            }

            Row {
                width: parent.width
                height: 17
                spacing: 5
                visible: root.mode === "join"
                Text {
                    text: "AVAILABLE SHARES"
                    color: root.textColor
                    font.pixelSize: 8
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.5
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    text: String(root.unpairedDevices.length) + " found"
                    color: root.mutedColor
                    font.pixelSize: 7
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            Column {
                width: parent.width
                spacing: 5
                visible: root.mode === "join"
                Repeater {
                    model: root.unpairedDevices
                    delegate: Rectangle {
                        id: nearbyRow
                        required property var modelData
                        property var outgoingRequest: root.outgoingFor(modelData.id)
                        width: parent.width
                        height: 44
                        radius: 9
                        color: root.surfaceColor
                        border.width: 1
                        border.color: root.borderColor

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 9
                            anchors.rightMargin: 7
                            spacing: 7

                            Column {
                                width: parent.width - 83
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 2
                                Text {
                                    width: parent.width
                                    text: String(nearbyRow.modelData.name || "A16EEN device")
                                    color: root.textColor
                                    font.pixelSize: 8
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                                Text {
                                    width: parent.width
                                    text: String(nearbyRow.modelData.session_title || nearbyRow.modelData.ip || "Ready to share")
                                    color: root.mutedColor
                                    font.pixelSize: 7
                                }
                            }

                            Rectangle {
                                width: 68
                                height: 25
                                radius: 7
                                anchors.verticalCenter: parent.verticalCenter
                                color: requestMouse.containsMouse ? root.hoverColor : root.subtleColor
                                border.width: 1
                                border.color: root.borderColor
                                Text {
                                    anchors.centerIn: parent
                                    text: nearbyRow.outgoingRequest && nearbyRow.outgoingRequest.status === "pending"
                                        ? "WAITING" : "JOIN"
                                    color: root.textColor
                                    font.pixelSize: 7
                                    font.weight: Font.DemiBold
                                }
                                MouseArea {
                                    id: requestMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    enabled: !root.busy && !(nearbyRow.outgoingRequest && nearbyRow.outgoingRequest.status === "pending")
                                    onClicked: root.requestDevice(nearbyRow.modelData)
                                }
                            }
                        }
                    }
                }
                Text {
                    visible: root.mode === "join" && root.unpairedDevices.length === 0
                    width: parent.width
                    text: root.discovering
                        ? "Scanning the local network…"
                        : (!root.hasScanned
                            ? "Tap Refresh to find active shares."
                            : (root.availableShares.length > 0
                                ? "All active shares are already connected."
                                : "No active shares found. Start Share on the other device and make sure both devices are on the same Wi-Fi."))
                    color: root.mutedColor
                    font.pixelSize: 8
                    wrapMode: Text.Wrap
                }

                Text {
                    visible: root.mode === "join" && root.discoveryMessage.length > 0
                        && (root.discoveryMessage.toLowerCase().includes("not running")
                            || root.discoveryMessage.toLowerCase().includes("failed")
                            || root.discoveryMessage.toLowerCase().includes("health check"))
                    width: parent.width
                    text: root.discoveryMessage
                    color: root.discoveryMessage.toLowerCase().includes("not running")
                        || root.discoveryMessage.toLowerCase().includes("failed") ? "#C35C54" : root.mutedColor
                    font.pixelSize: 7
                    wrapMode: Text.Wrap
                }
            }

            Row {
                width: parent.width
                height: 26
                spacing: 8
                visible: (root.localSession && root.localSession.active) || root.following

                Rectangle {
                    width: 28
                    height: 25
                    radius: 7
                    color: root.subtleColor
                    border.width: 1
                    border.color: root.borderColor
                    Text {
                        anchors.centerIn: parent
                        text: root.localSession && root.localSession.active && !root.localSession.paused ? "Ⅱ" : "▶"
                        color: root.iconColor
                        font.pixelSize: 10
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: !!(root.localSession && root.localSession.active)
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.runAction(["toggle"])
                    }
                }

                Rectangle {
                    width: 54
                    height: 25
                    radius: 7
                    color: root.subtleColor
                    border.width: 1
                    border.color: root.borderColor
                    Text {
                        anchors.centerIn: parent
                        text: "STOP"
                        color: root.secondaryColor
                        font.pixelSize: 7
                        font.weight: Font.DemiBold
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: !!(root.localSession && root.localSession.active)
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.runAction(["stop"])
                    }
                }

                Item { width: 1; height: 1 }
                Text {
                    text: root.following ? "FOLLOWING" : "LIVE"
                    color: root.accentColor
                    font.pixelSize: 7
                    font.weight: Font.DemiBold
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            Text {
                width: parent.width
                visible: root.statusMessage.length > 0
                text: root.statusMessage
                color: root.statusMessage.toLowerCase().includes("failed") || root.statusMessage.toLowerCase().includes("could not")
                    ? "#C35C54" : root.mutedColor
                font.pixelSize: 7
                wrapMode: Text.Wrap
            }
        }
    }
}
