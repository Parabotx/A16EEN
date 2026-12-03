import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root

    property var palette: null
    property var settings: ({
        enabled: false,
        daily: true,
        weekly: true,
        weekly_day: 6,
        monthly: false,
        monthly_day: "last"
    })
    property var entries: []
    property var formData: ({ good: "", bad: "", lessons: "", next: "", notes: "" })
    property string statusMessage: "Your reflections stay on this device."
    property string viewMode: "journal"
    property string entryType: "daily"
    property string entryDate: Qt.formatDate(new Date(), "yyyy-MM-dd")
    property string editingId: ""

    readonly property color textColor: root.palette && root.palette.textColor ? root.palette.textColor : "#171717"
    readonly property color secondaryColor: root.palette && root.palette.secondaryTextColor ? root.palette.secondaryTextColor : "#444444"
    readonly property color mutedColor: root.palette && root.palette.mutedTextColor ? root.palette.mutedTextColor : "#777777"
    readonly property color iconColor: root.palette && root.palette.iconColor ? root.palette.iconColor : "#1B1B1B"
    readonly property color borderColor: root.palette && root.palette.fieldBorderColor ? root.palette.fieldBorderColor : "#DADADA"
    readonly property color fieldColor: root.palette && root.palette.fieldColor ? root.palette.fieldColor : "#F7F7F7"
    readonly property color subtleColor: root.palette && root.palette.subtleSurfaceColor ? root.palette.subtleSurfaceColor : "#F0F0F0"
    readonly property color hoverColor: root.palette && root.palette.hoverSurfaceColor ? root.palette.hoverSurfaceColor : "#EAEAEA"
    readonly property color accentColor: root.palette && root.palette.actionColor ? root.palette.actionColor : "#C69A50"
    readonly property var weekdays: ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

    function parseObject(raw, fallback) {
        try {
            const parsed = JSON.parse(String(raw || "{}"))
            return parsed && typeof parsed === "object" ? parsed : fallback
        } catch (error) {
            return fallback
        }
    }

    function loadData() {
        if (!listProcess.running)
            listProcess.running = true
    }

    function applyData(raw) {
        const result = root.parseObject(raw, ({ ok: false }))
        if (!result.ok) {
            root.statusMessage = String(result.message || "Could not load your reflections.")
            return
        }
        if (result.settings)
            root.settings = result.settings
        root.entries = Array.isArray(result.entries) ? result.entries : []
    }

    function saveSettings() {
        const payload = {
            enabled: root.settings.enabled === true,
            daily: root.settings.daily !== false,
            weekly: root.settings.weekly !== false,
            weekly_day: Number(root.settings.weekly_day),
            monthly: root.settings.monthly === true,
            monthly_day: root.settings.monthly_day === "last" ? "last" : Number(root.settings.monthly_day)
        }
        settingsProcess.command = ["a16een-quick-tools", "reflection", "settings", JSON.stringify(payload)]
        settingsProcess.running = true
        root.statusMessage = "Saving reminder settings…"
    }

    function changeSetting(key, value) {
        const next = Object.assign({}, root.settings)
        next[key] = value
        root.settings = next
        root.saveSettings()
    }

    function toggleSetting(key) {
        root.changeSetting(key, !Boolean(root.settings[key]))
    }

    function cycleWeekday() {
        const next = (Number(root.settings.weekly_day || 6) + 1) % 7
        root.changeSetting("weekly_day", next)
    }

    function toggleMonthDay() {
        root.changeSetting("monthly_day", root.settings.monthly_day === "last" ? 1 : "last")
    }

    function beginNewEntry() {
        root.editingId = ""
        root.entryType = "daily"
        root.entryDate = Qt.formatDate(new Date(), "yyyy-MM-dd")
        root.formData = ({ good: "", bad: "", lessons: "", next: "", notes: "" })
        root.statusMessage = "Add a reflection for any date. Missed days are never auto-filled."
        root.viewMode = "editor"
    }

    function beginEdit(entry) {
        root.editingId = String(entry.id || "")
        root.entryType = String(entry.kind || "daily")
        root.entryDate = String(entry.period_start || Qt.formatDate(new Date(), "yyyy-MM-dd"))
        root.formData = {
            good: String(entry.good || ""),
            bad: String(entry.bad || ""),
            lessons: String(entry.lessons || ""),
            next: String(entry.next || ""),
            notes: String(entry.notes || "")
        }
        root.statusMessage = "Update this reflection and save your changes."
        root.viewMode = "editor"
    }

    function updateField(key, value) {
        if (String(root.formData[key] || "") === String(value || ""))
            return
        const next = Object.assign({}, root.formData)
        next[key] = String(value || "")
        root.formData = next
    }

    function saveEntry() {
        const payload = {
            id: root.editingId,
            kind: root.entryType,
            date: String(root.entryDate || "").trim(),
            good: String(root.formData.good || ""),
            bad: String(root.formData.bad || ""),
            lessons: String(root.formData.lessons || ""),
            next: String(root.formData.next || ""),
            notes: String(root.formData.notes || "")
        }
        saveProcess.command = ["a16een-quick-tools", "reflection", "save", JSON.stringify(payload)]
        saveProcess.running = true
        root.statusMessage = "Saving reflection…"
    }

    function handleSave(raw) {
        const result = root.parseObject(raw, ({ ok: false, message: "Could not save reflection." }))
        root.statusMessage = String(result.message || (result.ok ? "Reflection saved." : "Could not save reflection."))
        if (result.ok) {
            root.viewMode = "journal"
            root.loadData()
        }
    }

    function deleteEntry() {
        if (!root.editingId.length || deleteProcess.running)
            return
        deleteProcess.command = ["a16een-quick-tools", "reflection", "delete", root.editingId]
        deleteProcess.running = true
        root.statusMessage = "Deleting reflection…"
    }

    function handleDelete(raw) {
        const result = root.parseObject(raw, ({ ok: false, message: "Could not delete reflection." }))
        root.statusMessage = String(result.message || (result.ok ? "Reflection deleted." : "Could not delete reflection."))
        if (result.ok) {
            root.viewMode = "journal"
            root.editingId = ""
            root.loadData()
        }
    }

    function periodLabel(entry) {
        const kind = String(entry.kind || "daily")
        const start = String(entry.period_start || "")
        const end = String(entry.period_end || start)
        const label = kind.charAt(0).toUpperCase() + kind.slice(1)
        return label + "  ·  " + (start === end ? start : start + " — " + end)
    }

    Component.onCompleted: root.loadData()

    Process {
        id: listProcess
        command: ["a16een-quick-tools", "reflection", "list"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: root.applyData(text)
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
        id: settingsProcess
        command: ["a16een-quick-tools", "reflection", "settings"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                const result = root.parseObject(text, ({ ok: false }))
                if (result.settings)
                    root.settings = result.settings
                root.statusMessage = result.ok ? "Reminder settings saved." : String(result.message || "Could not save settings.")
                root.loadData()
            }
        }
    }

    Process {
        id: saveProcess
        command: ["a16een-quick-tools", "reflection", "save"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: root.handleSave(text)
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
        id: deleteProcess
        command: ["a16een-quick-tools", "reflection", "delete"]
        running: false
        stdout: StdioCollector {
            onStreamFinished: root.handleDelete(text)
        }
    }

    Flickable {
        id: pageFlick
        anchors.fill: parent
        contentWidth: width
        contentHeight: pageContent.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick

        Column {
            id: pageContent
            width: pageFlick.width
            spacing: 8

            Rectangle {
                width: parent.width
                height: 57
                radius: 11
                color: root.settings.enabled ? root.subtleColor : root.fieldColor
                border.width: 1
                border.color: root.settings.enabled ? root.accentColor : root.borderColor

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 11
                    anchors.rightMargin: 10
                    spacing: 8

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 52
                        spacing: 3

                        Text {
                            width: parent.width
                            text: "Reflection reminders"
                            color: root.textColor
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                        }

                        Text {
                            width: parent.width
                            text: root.settings.enabled ? "Enabled · prompts follow your schedule" : "Off by default · turn on when you're ready"
                            color: root.mutedColor
                            font.pixelSize: 8
                            elide: Text.ElideRight
                        }
                    }

                    Rectangle {
                        width: 38
                        height: 22
                        radius: 12
                        color: root.settings.enabled ? root.accentColor : root.borderColor
                        anchors.verticalCenter: parent.verticalCenter

                        Rectangle {
                            width: 16
                            height: 16
                            radius: 9
                            y: 3
                            x: root.settings.enabled ? 19 : 3
                            color: "#FFFFFF"
                            Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleSetting("enabled")
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    z: -1
                    onClicked: root.toggleSetting("enabled")
                }
            }

            Column {
                width: parent.width
                spacing: 5
                opacity: root.settings.enabled ? 1 : 0.55

                Row {
                    width: parent.width
                    height: 14

                    Text {
                        text: "REMINDER SCHEDULE"
                        color: root.mutedColor
                        font.pixelSize: 7
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.7
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Item { width: 1; height: 1 }
                }

                Repeater {
                    model: [
                        { key: "daily", label: "Daily", detail: "Review yesterday after your next login" },
                        { key: "weekly", label: "Weekly", detail: "A wider review on your chosen weekday" },
                        { key: "monthly", label: "Monthly", detail: "A month-in-review on your chosen date" }
                    ]

                    delegate: Rectangle {
                        required property var modelData
                        width: pageContent.width
                        height: 43
                        radius: 9
                        color: root.fieldColor
                        border.width: 1
                        border.color: root.borderColor
                        opacity: root.settings.enabled ? 1 : 0.7

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 9
                            anchors.rightMargin: 9
                            spacing: 7

                            Column {
                                width: parent.width - 55
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 2

                                Text {
                                    text: modelData.label
                                    color: root.textColor
                                    font.pixelSize: 9
                                    font.weight: Font.DemiBold
                                }

                                Text {
                                    width: parent.width
                                    text: modelData.detail
                                    color: root.mutedColor
                                    font.pixelSize: 7
                                    elide: Text.ElideRight
                                }
                            }

                            Item { width: 1; height: 1 }

                            Rectangle {
                                width: 31
                                height: 18
                                radius: 10
                                anchors.verticalCenter: parent.verticalCenter
                                color: root.settings[modelData.key] ? root.accentColor : root.borderColor

                                Rectangle {
                                    width: 12
                                    height: 12
                                    radius: 7
                                    y: 3
                                    x: root.settings[modelData.key] ? 16 : 3
                                    color: "#FFFFFF"
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: root.settings.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    enabled: root.settings.enabled
                                    onClicked: root.toggleSetting(modelData.key)
                                }
                            }
                        }
                    }
                }

                Row {
                    width: parent.width
                    height: 28
                    visible: root.settings.enabled && root.settings.weekly

                    Text {
                        text: "Weekly day"
                        color: root.secondaryColor
                        font.pixelSize: 8
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Item { width: Math.max(8, parent.width - 160); height: 1 }

                    Rectangle {
                        width: 100
                        height: 25
                        radius: 8
                        color: root.subtleColor
                        border.width: 1
                        border.color: root.borderColor

                        Text {
                            anchors.centerIn: parent
                            text: root.weekdays[Math.max(0, Math.min(6, Number(root.settings.weekly_day || 0)))] + "  ›"
                            color: root.textColor
                            font.pixelSize: 8
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.cycleWeekday()
                        }
                    }
                }

                Row {
                    width: parent.width
                    height: 28
                    visible: root.settings.enabled && root.settings.monthly

                    Text {
                        text: "Monthly day"
                        color: root.secondaryColor
                        font.pixelSize: 8
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Item { width: Math.max(8, parent.width - 160); height: 1 }

                    Rectangle {
                        width: 100
                        height: 25
                        radius: 8
                        color: root.subtleColor
                        border.width: 1
                        border.color: root.borderColor

                        Text {
                            anchors.centerIn: parent
                            text: root.settings.monthly_day === "last" ? "Last day  ›" : "1st day  ›"
                            color: root.textColor
                            font.pixelSize: 8
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleMonthDay()
                        }
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: root.borderColor
                opacity: 0.8
            }

            Row {
                width: parent.width
                height: 28
                spacing: 6

                Text {
                    text: root.viewMode === "editor" ? (root.editingId.length ? "EDIT REFLECTION" : "NEW REFLECTION") : "YOUR JOURNAL"
                    color: root.mutedColor
                    font.pixelSize: 7
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.7
                    anchors.verticalCenter: parent.verticalCenter
                }

                Item { width: Math.max(8, parent.width - 160); height: 1 }

                Rectangle {
                    width: 90
                    height: 26
                    radius: 8
                    color: root.accentColor

                    Text {
                        anchors.centerIn: parent
                        text: root.viewMode === "editor" ? "Back to journal" : "+ Add entry"
                        color: "#FFFFFF"
                        font.pixelSize: 8
                        font.weight: Font.DemiBold
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.viewMode === "editor")
                                root.viewMode = "journal"
                            else
                                root.beginNewEntry()
                        }
                    }
                }
            }

            Column {
                visible: root.viewMode === "editor"
                width: parent.width
                spacing: 6

                Row {
                    width: parent.width
                    spacing: 6
                    height: 31

                    Rectangle {
                        width: (parent.width - 12) / 3
                        height: 29
                        radius: 8
                        color: root.entryType === "daily" ? root.accentColor : root.subtleColor
                        border.width: 1
                        border.color: root.borderColor

                        Text {
                            anchors.centerIn: parent
                            text: "Daily"
                            color: root.entryType === "daily" ? "#FFFFFF" : root.secondaryColor
                            font.pixelSize: 8
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.entryType = "daily"
                        }
                    }

                    Rectangle {
                        width: (parent.width - 12) / 3
                        height: 29
                        radius: 8
                        color: root.entryType === "weekly" ? root.accentColor : root.subtleColor
                        border.width: 1
                        border.color: root.borderColor

                        Text {
                            anchors.centerIn: parent
                            text: "Weekly"
                            color: root.entryType === "weekly" ? "#FFFFFF" : root.secondaryColor
                            font.pixelSize: 8
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.entryType = "weekly"
                        }
                    }

                    Rectangle {
                        width: (parent.width - 12) / 3
                        height: 29
                        radius: 8
                        color: root.entryType === "monthly" ? root.accentColor : root.subtleColor
                        border.width: 1
                        border.color: root.borderColor

                        Text {
                            anchors.centerIn: parent
                            text: "Monthly"
                            color: root.entryType === "monthly" ? "#FFFFFF" : root.secondaryColor
                            font.pixelSize: 8
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.entryType = "monthly"
                        }
                    }
                }

                Row {
                    width: parent.width
                    spacing: 7
                    height: 33

                    Text {
                        text: "Date"
                        color: root.secondaryColor
                        font.pixelSize: 8
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Rectangle {
                        width: 118
                        height: 30
                        radius: 8
                        color: root.fieldColor
                        border.width: 1
                        border.color: root.borderColor

                        TextInput {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 6
                            verticalAlignment: TextInput.AlignVCenter
                            text: root.entryDate
                            color: root.textColor
                            font.pixelSize: 9
                            selectByMouse: true
                            onTextChanged: root.entryDate = text
                        }
                    }

                    Text {
                        width: parent.width - 145
                        text: root.entryType === "daily" ? "One day" : (root.entryType === "weekly" ? "Full Monday–Sunday week" : "Full calendar month")
                        color: root.mutedColor
                        font.pixelSize: 7
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight
                    }
                }

                Repeater {
                    model: [
                        { key: "good", label: "WHAT WENT WELL", hint: "Wins, progress, good decisions…" },
                        { key: "bad", label: "WHAT DIDN'T GO WELL", hint: "Challenges, distractions, things to improve…" },
                        { key: "lessons", label: "WHAT I LEARNED", hint: "A lesson, insight, or realization…" },
                        { key: "next", label: "WHAT I'LL DO NEXT", hint: "One practical action for the next period…" },
                        { key: "notes", label: "OTHER NOTES", hint: "Anything else worth remembering…" }
                    ]

                    delegate: Rectangle {
                        required property var modelData
                        width: pageContent.width
                        height: 61
                        radius: 8
                        color: root.fieldColor
                        border.width: 1
                        border.color: root.borderColor

                        Column {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            anchors.topMargin: 5
                            anchors.bottomMargin: 4
                            spacing: 2

                            Text {
                                text: modelData.label
                                color: root.mutedColor
                                font.pixelSize: 7
                                font.weight: Font.DemiBold
                                font.letterSpacing: 0.4
                            }

                            Item {
                                width: parent.width
                                height: 39

                                Text {
                                    anchors.fill: parent
                                    visible: String(root.formData[modelData.key] || "").length === 0
                                    text: modelData.hint
                                    color: root.mutedColor
                                    opacity: 0.75
                                    font.pixelSize: 8
                                    wrapMode: Text.WordWrap
                                    verticalAlignment: Text.AlignTop
                                }

                                TextEdit {
                                    anchors.fill: parent
                                    text: String(root.formData[modelData.key] || "")
                                    color: root.textColor
                                    font.pixelSize: 8
                                    wrapMode: TextEdit.Wrap
                                    selectByMouse: true
                                    textFormat: TextEdit.PlainText
                                    onTextChanged: root.updateField(modelData.key, text)
                                }
                            }
                        }
                    }
                }

                Row {
                    width: parent.width
                    height: 32
                    spacing: 7

                    Rectangle {
                        width: root.editingId.length ? (parent.width - 78) / 2 : (parent.width - 7)
                        height: 30
                        radius: 8
                        color: root.accentColor

                        Text {
                            anchors.centerIn: parent
                            text: "Save reflection"
                            color: "#FFFFFF"
                            font.pixelSize: 9
                            font.weight: Font.DemiBold
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            enabled: !saveProcess.running
                            onClicked: root.saveEntry()
                        }
                    }

                    Rectangle {
                        visible: root.editingId.length > 0
                        width: visible ? (parent.width - 78) / 2 : 0
                        height: 30
                        radius: 8
                        color: root.subtleColor
                        border.width: 1
                        border.color: root.borderColor

                        Text {
                            anchors.centerIn: parent
                            text: "Delete"
                            color: root.secondaryColor
                            font.pixelSize: 9
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            enabled: !deleteProcess.running
                            onClicked: root.deleteEntry()
                        }
                    }

                    Rectangle {
                        width: root.editingId.length ? 64 : 0
                        height: 30
                        visible: root.editingId.length > 0
                        radius: 8
                        color: root.subtleColor

                        Text {
                            anchors.centerIn: parent
                            text: "Cancel"
                            color: root.secondaryColor
                            font.pixelSize: 8
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.viewMode = "journal"
                        }
                    }
                }
            }

            Column {
                visible: root.viewMode === "journal"
                width: parent.width
                spacing: 6

                Text {
                    visible: root.entries.length === 0
                    width: parent.width
                    text: "No reflections yet. Add an entry whenever you want; you can also fill in days you missed."
                    color: root.mutedColor
                    font.pixelSize: 8
                    wrapMode: Text.WordWrap
                }

                Repeater {
                    model: root.entries.slice(0, 30)

                    delegate: Rectangle {
                        required property var modelData
                        width: pageContent.width
                        height: 55
                        radius: 9
                        color: root.fieldColor
                        border.width: 1
                        border.color: root.borderColor

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 9
                            anchors.rightMargin: 7
                            spacing: 8

                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 70
                                spacing: 4

                                Text {
                                    width: parent.width
                                    text: root.periodLabel(modelData)
                                    color: root.textColor
                                    font.pixelSize: 8
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }

                                Text {
                                    width: parent.width
                                    text: String(modelData.good || modelData.bad || modelData.notes || "Reflection saved").replace(/\s+/g, " ")
                                    color: root.mutedColor
                                    font.pixelSize: 7
                                    elide: Text.ElideRight
                                }
                            }

                            Item { width: 1; height: 1 }

                            Rectangle {
                                width: 52
                                height: 25
                                radius: 7
                                color: root.subtleColor
                                anchors.verticalCenter: parent.verticalCenter
                                border.width: 1
                                border.color: root.borderColor

                                Text {
                                    anchors.centerIn: parent
                                    text: "Open"
                                    color: root.secondaryColor
                                    font.pixelSize: 8
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.beginEdit(modelData)
                                }
                            }
                        }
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
