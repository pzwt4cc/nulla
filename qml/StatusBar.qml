import QtQuick

Rectangle {
    id: root

    property bool darkMode: true
    property var theme: ({})
    property var radii: ({})
    property var activeTab: null
    property int zoomPercent: 100
    property int selectedChars: 0
    property bool savedIndicator: false
    property var ui: ({})
    property color bgShell: "#0d0e11"
    property color bgSurfaceElev: "#1c1f27"
    property color borderSubtle: "#222630"
    property color borderControl: "#313644"
    property color fgMain: "#f0f2f6"
    property color fgMuted: "#9ca3b4"
    property color fgGutter: "#565d6e"

    signal gotoLineClicked
    signal languageClicked
    signal zoomInRequested
    signal zoomOutRequested
    signal zoomResetRequested

    readonly property int btnRadius: (radii && radii.btnSm !== undefined) ? radii.btnSm : 4

    implicitHeight: 34
    height: implicitHeight
    clip: true
    color: "transparent"

    Rectangle {
        width: parent.width
        height: 1
        anchors.top: parent.top
        color: root.borderSubtle
    }

    Item {
        x: 10
        y: 0
        width: Math.max(0, rightStatusRow.x - 22)
        height: parent.height
        clip: true

        Row {
            id: leftInfoRow
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            M3Button {
                anchors.verticalCenter: parent.verticalCenter
                text: (root.ui.statusLn || "Ln") + " " + (root.activeTab ? root.activeTab.cursorLine : 1) + ", " + (root.ui.statusCol || "Col") + " " + (root.activeTab ? root.activeTab.cursorColumn : 1) + (root.selectedChars > 0 ? (" · " + root.selectedChars + " " + (root.ui.statusSel || "sel")) : "")
                ghost: true
                darkMode: root.darkMode
                theme: root.theme
                radii: root.radii
                buttonHeight: 24
                horizontalPadding: 7
                fontPixelSize: 12
                cornerRadius: root.btnRadius
                tooltipText: root.ui.statusGotoTip || "Go to Line (Ctrl+G)"
                onClicked: root.gotoLineClicked()
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "·"
                color: root.fgGutter
                font.pixelSize: 12
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                readonly property int lines: root.activeTab ? root.activeTab.lineCount : 1
                text: lines + " " + (lines === 1 ? (root.ui.statusLineOne || "line") : (root.ui.statusLineMany || "lines"))
                color: root.fgMuted
                font.pixelSize: 12
            }

            Row {
                readonly property bool isModified: root.activeTab ? root.activeTab.modified : false
                readonly property bool showSaved: !isModified && root.savedIndicator
                readonly property bool shown: isModified || showSaved
                property bool lastWasSaved: false
                readonly property bool displaySaved: showSaved || (!isModified && lastWasSaved)
                onShowSavedChanged: if (showSaved) lastWasSaved = true
                onIsModifiedChanged: if (isModified) lastWasSaved = false
                visible: opacity > 0.01
                opacity: shown ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutQuad } }
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                leftPadding: 2

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "·"
                    color: root.fgGutter
                    font.pixelSize: 12
                }

                Rectangle {
                    width: 6
                    height: 6
                    radius: 3
                    anchors.verticalCenter: parent.verticalCenter
                    color: parent.displaySaved ? (root.theme.accent || (root.darkMode ? "#7aa2f7" : "#2563eb")) : root.fgMain
                    Behavior on color { ColorAnimation { duration: 120; easing.type: Easing.OutQuad } }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: parent.displaySaved ? (root.ui.statusSaved || "Saved") : (root.ui.statusUnsaved || "Unsaved")
                    color: parent.displaySaved ? (root.theme.accentStrong || root.fgMain) : root.fgMain
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    Behavior on color { ColorAnimation { duration: 120; easing.type: Easing.OutQuad } }
                }
            }
        }
    }

    Row {
        id: rightStatusRow
        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4

        M3Button {
            anchors.verticalCenter: parent.verticalCenter
            text: root.activeTab ? (root.activeTab.statusLanguage === "Plain" ? (root.ui.langPlain || "Plain") : root.activeTab.statusLanguage) : (root.ui.langPlain || "Plain")
            iconKind: "chevron"
            iconOnRight: true
            iconSize: 11
            ghost: true
            darkMode: root.darkMode
            theme: root.theme
            radii: root.radii
            buttonHeight: 24
            horizontalPadding: 8
            fontPixelSize: 12
            cornerRadius: root.btnRadius
            tooltipText: root.ui.statusLangTip || "Change syntax language"
            onClicked: root.languageClicked()
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "·"
            color: root.fgGutter
            font.pixelSize: 12
        }

        M3Button {
            anchors.verticalCenter: parent.verticalCenter
            iconKind: "minus"
            iconOnly: true
            ghost: true
            darkMode: root.darkMode
            theme: root.theme
            radii: root.radii
            buttonHeight: 24
            buttonWidth: 22
            iconSize: 12
            cornerRadius: root.btnRadius
            tooltipText: root.ui.statusZoomOutTip || "Zoom Out (Ctrl+-)"
            onClicked: root.zoomOutRequested()
        }

        M3Button {
            anchors.verticalCenter: parent.verticalCenter
            text: root.zoomPercent + "%"
            ghost: true
            darkMode: root.darkMode
            theme: root.theme
            radii: root.radii
            buttonHeight: 24
            horizontalPadding: 7
            fontPixelSize: 12
            cornerRadius: root.btnRadius
            tooltipText: root.ui.statusZoomResetTip || "Reset Zoom (Ctrl+0)"
            onClicked: root.zoomResetRequested()
        }

        M3Button {
            anchors.verticalCenter: parent.verticalCenter
            iconKind: "plus"
            iconOnly: true
            ghost: true
            darkMode: root.darkMode
            theme: root.theme
            radii: root.radii
            buttonHeight: 24
            buttonWidth: 22
            iconSize: 12
            cornerRadius: root.btnRadius
            tooltipText: root.ui.statusZoomInTip || "Zoom In (Ctrl++)"
            onClicked: root.zoomInRequested()
        }
    }
}
