import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.ui

PanelWindow {
    id: root

    required property var modelData
    required property string navbarPosition
    property bool dockVisible: true
    property var prompts: []
    property var formData: ({ good: "", bad: "", lessons: "", next: "", notes: "" })
    property bool startupChecked: false
    property string actionMode: ""
    property string statusMessage: "Your reflection is saved only on this device."

    readonly property real screenWidth: root.modelData ? root.modelData.width : 1280
    readonly property real screenHeight: root.modelData ? root.modelData.height : 800
    readonly property var currentPrompt: root.prompts.length ? root.prompts[0] : ({})
    readonly property color textColor: "#F3F0E9"
    readonly property color secondaryColor: "#B6B1A6"
    readonly property color mutedColor: "#89877F"
    readonly property color accentColor: "#D3A95F"
    readonly property color panelColor: "#171817"
    readonly property color fieldColor: "#202220"
    readonly property color borderColor: "#393B36"

    visible: root.prompts.length > 0 && root.dockVisible && root.modelData !== null
    screen: root.modelData
    color: "transparent"
    aboveWindows: true
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0
    focusable: visible
    width: root.screenWidth
    height: root.screenHeight

    anchors {
        left: true
        right: true
        top: true
        bottom: true
    }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "a16een-reflection-prompt"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    function loadStartupPrompts(raw) {
        let result = ({})
        try {
            result = JSON.parse(String(raw || "{}"))
        } catch (error) {
            root.statusMessage = "Reflection could not read its reminder schedule."
            return
        }
        if (result && Array.isArray(result.pending)) {
            root.prompts = result.pending
            root.statusMessage = root.prompts.length
                ? "Take a moment to review this period. You can save or skip it."
                : "No reflection is due today."
            root.formData = ({ good: "", bad: "", lessons: "", next: "", notes: "" })
        } else {
            root.statusMessage = String(result.message || "Reflection reminders are unavailable.")
        }
    }

    function updateField(key, value) {
        const next = Object.assign({}, root.formData)
        next[key] = String(value || "")
        root.formData = next
    }

    function submitSave() {
        if (saveProcess.running || skipProcess.running || !root.prompts.length)
            return
        const prompt = root.currentPrompt
        const payload = {
            id: String(prompt.id || ""),
            kind: String(prompt.kind || "daily"),
            period_start: String(prompt.period_start || ""),
            period_end: String(prompt.period_end || ""),
            good: String(root.formData.good || ""),
            bad: String(root.formData.bad || ""),
            lessons: String(root.formData.lessons || ""),
            next: String(root.formData.next || ""),
            notes: String(root.formData.notes || "")
        }
        if (![payload.good, payload.bad, payload.lessons, payload.next, payload.notes].some(value => value.trim().length)) {
            root.statusMessage = "Add at least one thought before saving."
            return
        }
        root.actionMode = "save"
        root.statusMessage = "Saving your reflection…"
        saveProcess.command = ["a16een-quick-tools", "reflection", "save", JSON.stringify(payload)]
        saveProcess.running = true
    }

    function skipCurrent() {
        if (saveProcess.running || skipProcess.running || !root.prompts.length)
            return
        root.actionMode = "skip"
        root.statusMessage = "Skipping this reminder…"
        skipProcess.command = ["a16een-quick-tools", "reflection", "skip", String(root.currentPrompt.id || "")]
        skipProcess.running = true
    }

    function finishAction(raw) {
        let result = ({})
        try {
            result = JSON.parse(String(raw || "{}"))
        } catch (error) {
            root.statusMessage = "Reflection could not read the result. Your entry was not cleared."
            return
        }
        root.statusMessage = String(result.message || (result.ok ? "Done." : "Something went wrong."))
        if (!result.ok)
            return
        root.prompts = root.prompts.slice(1)
        root.formData = ({ good: "", bad: "", lessons: "", next: "", notes: "" })
        root.actionMode = ""
        if (!root.prompts.length)
            root.statusMessage = "All caught up. Have a good day."
        else
            root.statusMessage = root.prompts.length + " more reflection reminder(s) remain."
    }

    Timer {
        id: startupDelay
        interval: 1100
        repeat: false
        running: true
        onTriggered: {
            if (!root.startupChecked && !startupProcess.running) {
                root.startupChecked = true
                startupProcess.running = true
            }
        }
    }

    Process {
        id: startupProcess
        command: ["a16een-quick-tools", "reflection", "startup"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: root.loadStartupPrompts(text)
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const message = String(text || "").trim()
                if (message.length)
                    root.statusMessage = message.slice(0, 180)
            }
        }
    }

    Process {
        id: saveProcess
        command: ["a16een-quick-tools", "reflection", "save"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: root.finishAction(text)
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const message = String(text || "").trim()
                if (message.length)
                    root.statusMessage = message.slice(0, 180)
            }
        }
    }

    Process {
        id: skipProcess
        command: ["a16een-quick-tools", "reflection", "skip"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: root.finishAction(text)
        }
        stderr: StdioCollector {
            onStreamFinished: {
                const message = String(text || "").trim()
                if (message.length)
                    root.statusMessage = message.slice(0, 180)
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        color: "#99000000"
        opacity: root.visible ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 160 } }
    }

    Item {
        id: card
        anchors.centerIn: parent
        width: Math.min(470, root.screenWidth - 28)
        height: Math.min(610, root.screenHeight - 28)
        opacity: root.visible ? 1 : 0
        scale: root.visible ? 1 : 0.975
        Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }

        Rectangle {
            anchors.fill: parent
            radius: 20
            color: root.panelColor
            border.width: 1
            border.color: root.borderColor

            Rectangle {
                anchors.fill: parent
                anchors.margins: -5
                radius: 24
                color: "#50000000"
                z: -1
            }

            Column {
                anchors.fill: parent
                anchors.margins: 18
                spacing: 10

                Row {
                    width: parent.width
                    height: 30
                    spacing: 8

                    Rectangle {
                        width: 28
                        height: 28
                        radius: 9
                        color: "#30291D"
                        anchors.verticalCenter: parent.verticalCenter

                        Text {
                            anchors.centerIn: parent
                            text: "✳"
                            color: root.accentColor
                            font.pixelSize: 17
                        }
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        width: parent.width - 70

                        Text {
                            text: "A MOMENT TO REFLECT"
                            color: root.secondaryColor
                            font.pixelSize: 8
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.2
                        }

                        Text {
                            text: "Your personal check-in"
                            color: root.textColor
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                        }
                    }

                    Item { width: 1; height: 1 }
                }

                Rectangle {
                    width: parent.width
                    height: 1
                    color: root.borderColor
                }

                Row {
                    width: parent.width
                    height: 42

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        Text {
                            text: String(root.currentPrompt.title || "Reflection")
                            color: root.textColor
                            font.pixelSize: 17
                            font.weight: Font.DemiBold
                        }

                        Text {
                            text: String(root.currentPrompt.period_label || "")
                            color: root.accentColor
                            font.pixelSize: 9
                            font.weight: Font.Medium
                        }
                    }
                }

                Text {
                    width: parent.width
                    text: "Look back honestly, without judging yourself. Capture the good, the difficult, and one thing you want to carry forward."
                    color: root.secondaryColor
                    font.pixelSize: 9
                    wrapMode: Text.WordWrap
                }

                Flickable {
                    id: promptFlick
                    width: parent.width
                    height: Math.max(120, parent.height - 235)
                    contentWidth: width
                    contentHeight: promptFields.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Column {
                        id: promptFields
                        width: promptFlick.width
                        spacing: 8

                        Repeater {
                            model: [
                                { key: "good", label: "WHAT WENT WELL", hint: "Wins, progress, good decisions…" },
                                { key: "bad", label: "WHAT DIDN'T GO WELL", hint: "Challenges, distractions, things to improve…" },
                                { key: "lessons", label: "WHAT DID I LEARN", hint: "A lesson, insight, or realization…" },
                                { key: "next", label: "WHAT WILL I DO NEXT", hint: "One practical action for the next period…" },
                                { key: "notes", label: "OTHER NOTES", hint: "Anything else worth remembering…" }
                            ]

                            delegate: Rectangle {
                                required property var modelData
                                width: promptFields.width
                                height: 66
                                radius: 10
                                color: root.fieldColor
                                border.width: 1
                                border.color: root.borderColor

                                Column {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    anchors.topMargin: 7
                                    anchors.bottomMargin: 6
                                    spacing: 4

                                    Text {
                                        text: modelData.label
                                        color: root.mutedColor
                                        font.pixelSize: 7
                                        font.weight: Font.DemiBold
                                        font.letterSpacing: 0.55
                                    }

                                    Item {
                                        width: parent.width
                                        height: 40

                                        Text {
                                            anchors.fill: parent
                                            visible: String(root.formData[modelData.key] || "").length === 0
                                            text: modelData.hint
                                            color: root.mutedColor
                                            opacity: 0.75
                                            font.pixelSize: 9
                                            wrapMode: Text.WordWrap
                                            verticalAlignment: Text.AlignTop
                                        }

                                        TextEdit {
                                            anchors.fill: parent
                                            text: String(root.formData[modelData.key] || "")
                                            color: root.textColor
                                            font.pixelSize: 9
                                            wrapMode: TextEdit.Wrap
                                            selectByMouse: true
                                            textFormat: TextEdit.PlainText
                                            onTextChanged: root.updateField(modelData.key, text)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Row {
                    width: parent.width
                    height: 36
                    spacing: 8

                    Rectangle {
                        width: 76
                        height: 34
                        radius: 9
                        color: root.fieldColor
                        border.width: 1
                        border.color: root.borderColor

                        Text {
                            anchors.centerIn: parent
                            text: "Skip"
                            color: root.secondaryColor
                            font.pixelSize: 9
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            enabled: !saveProcess.running && !skipProcess.running
                            onClicked: root.skipCurrent()
                        }
                    }

                    Item { width: 1; height: 1 }

                    Rectangle {
                        width: 124
                        height: 34
                        radius: 9
                        color: "#30291D"
                        border.width: 1
                        border.color: "#6F5934"

                        Text {
                            anchors.centerIn: parent
                            text: "Not now"
                            color: root.accentColor
                            font.pixelSize: 9
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.prompts = []
                        }
                    }

                    Rectangle {
                        width: Math.max(100, parent.width - 76 - 124 - 16 - 2)
                        height: 34
                        radius: 9
                        color: root.accentColor
                        opacity: saveProcess.running || skipProcess.running ? 0.55 : 1

                        Text {
                            anchors.centerIn: parent
                            text: saveProcess.running ? "Saving…" : "Save reflection"
                            color: "#171817"
                            font.pixelSize: 9
                            font.weight: Font.DemiBold
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            enabled: !saveProcess.running && !skipProcess.running
                            onClicked: root.submitSave()
                        }
                    }
                }

                Text {
                    width: parent.width
                    text: root.statusMessage
                    color: root.mutedColor
                    font.pixelSize: 7
                    wrapMode: Text.WordWrap
                }
            }
        }
    }

    onVisibleChanged: {
        if (visible)
            Qt.callLater(() => card.forceActiveFocus())
    }
}
