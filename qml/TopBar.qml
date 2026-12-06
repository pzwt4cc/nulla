import QtQuick

Rectangle {
    id: root

    property bool darkMode: true
    property var theme: ({})
    property var radii: ({})
    property var activeTab: null
    property bool showWindowControls: false
    property bool isMaximized: false
    property bool menuOpened: false
    property bool compactMode: false
    property var ui: ({})

    property color bgHeader: "#0d0e11"
    property color bgSurfaceElev: "#1c1f27"
    property color borderSubtle: "#222630"
    property color borderControl: "#313644"
    property color fgMain: "#f0f2f6"
    property color fgMuted: "#9ca3b4"

    signal moveWindowRequested
    signal toggleMaximizeRequested
    signal minimizeRequested
    signal closeWindowRequested
    signal newTabRequested
    signal openFileRequested
    signal saveFileRequested
    signal findRequested
    signal settingsRequested
    signal menuToggleRequested(real anchorX)

    readonly property int btnRadius: root.compactMode ? ((root.radii && root.radii.bar !== undefined) ? root.radii.bar : 6) : ((root.radii && root.radii.btnSm !== undefined) ? root.radii.btnSm : 4)

    implicitHeight: root.compactMode ? 36 : 48
    height: implicitHeight
    clip: true
    color: "transparent"

    MouseArea {
        anchors.fill: parent
        property real pressX: 0
        property real pressY: 0
        property bool dragStarted: false
        onPressed: function (mouse) {
            pressX = mouse.x;
            pressY = mouse.y;
            dragStarted = false;
        }
        onPositionChanged: function (mouse) {
            if (pressed && !dragStarted && (Math.abs(mouse.x - pressX) > 4 || Math.abs(mouse.y - pressY) > 4)) {
                dragStarted = true;
                root.moveWindowRequested();
            }
        }
        onReleased: dragStarted = false
        onDoubleClicked: root.toggleMaximizeRequested()
    }

    Rectangle {
        id: actionGroup
        anchors.left: parent.left
        anchors.leftMargin: root.compactMode ? 6 : 10
        anchors.verticalCenter: parent.verticalCenter
        height: root.compactMode ? 26 : 32
        width: Math.min(groupRow.implicitWidth + (root.compactMode ? 0 : 4), Math.max(0, root.width - rightControls.width - (root.compactMode ? 20 : 30)))
        visible: width > 8
        clip: true
        radius: (root.radii && root.radii.bar !== undefined) ? root.radii.bar : 6
        color: root.compactMode ? "transparent" : root.bgSurfaceElev
        border.width: root.compactMode ? 0 : 1
        border.color: root.borderControl

        Rectangle {
            visible: !root.compactMode
            anchors.top: parent.top
            anchors.topMargin: 1
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 5
            anchors.rightMargin: 5
            height: 1
            color: root.theme.sheen || (root.darkMode ? "#12ffffff" : "#80ffffff")
        }

        Row {
            id: groupRow
            anchors.left: parent.left
            anchors.leftMargin: root.compactMode ? 0 : 2
            anchors.verticalCenter: parent.verticalCenter
            spacing: root.compactMode ? 2 : 0

            M3Button {
                iconKind: "plus"
                iconOnly: true
                ghost: true
                buttonHeight: root.compactMode ? 26 : 28
                buttonWidth: root.compactMode ? 28 : 30
                iconSize: 15
                radii: root.radii
                cornerRadius: root.btnRadius
                darkMode: root.darkMode
                theme: root.theme
                tooltipText: root.ui.newTabTip || "New Tab (Ctrl+T)"
                onClicked: root.newTabRequested()
            }

            Rectangle {
                visible: !root.compactMode
                width: 1
                height: 16
                anchors.verticalCenter: parent.verticalCenter
                color: root.borderSubtle
            }

            M3Button {
                iconKind: "folder"
                text: root.ui.open || "Open"
                ghost: true
                buttonHeight: root.compactMode ? 26 : 28
                horizontalPadding: root.compactMode ? 9 : 11
                iconSize: 14
                fontPixelSize: 12
                radii: root.radii
                cornerRadius: root.btnRadius
                darkMode: root.darkMode
                theme: root.theme
                tooltipText: root.ui.openFileTip || "Open File (Ctrl+O)"
                onClicked: root.openFileRequested()
            }

            Rectangle {
                visible: !root.compactMode
                width: 1
                height: 16
                anchors.verticalCenter: parent.verticalCenter
                color: root.borderSubtle
            }

            M3Button {
                readonly property bool isDirty: root.activeTab ? root.activeTab.modified : false
                iconKind: "save"
                text: root.ui.save || "Save"
                ghost: !isDirty
                primaryFill: isDirty
                buttonHeight: root.compactMode ? 26 : 28
                horizontalPadding: root.compactMode ? 9 : 11
                iconSize: 14
                fontPixelSize: 12
                radii: root.radii
                cornerRadius: root.btnRadius
                darkMode: root.darkMode
                theme: root.theme
                tooltipText: root.ui.saveFileTip || "Save File (Ctrl+S)"
                onClicked: root.saveFileRequested()
            }
        }
    }

    Item {
        id: centerBadge
        readonly property bool dirty: root.activeTab ? root.activeTab.modified : false
        readonly property real fixedContentWidth: 16 + 8 + (dirty ? 14 : 0)
        readonly property string displayTitle: (root.activeTab && root.activeTab.filePath !== "") ? root.activeTab.fileName : (root.ui.untitled || "Untitled")
        readonly property real leftBound: actionGroup.visible ? (actionGroup.x + actionGroup.width + (root.compactMode ? 8 : 10)) : (root.compactMode ? 8 : 10)
        readonly property real rightBound: root.width - rightControls.width - (root.compactMode ? 16 : 20)

        x: leftBound
        width: Math.max(0, rightBound - leftBound)
        anchors.verticalCenter: parent.verticalCenter
        height: root.compactMode ? 26 : 28
        visible: width >= 24
        clip: true

        TextMetrics {
            id: titleMetrics
            font.pixelSize: 13
            font.weight: Font.DemiBold
            text: centerBadge.displayTitle
        }

        Item {
            id: titleRow
            readonly property real naturalTitleW: Math.ceil(Math.max(titleMetrics.advanceWidth, titleMetrics.width)) + 4
            readonly property real maxRowW: Math.max(0, centerBadge.width - 8)
            readonly property real idealW: centerBadge.fixedContentWidth + naturalTitleW
            readonly property real rowW: Math.min(idealW, maxRowW)
            width: rowW
            height: parent.height
            x: Math.round(Math.max(0, Math.min(centerBadge.width - rowW, (root.width - rowW) * 0.5 - centerBadge.x)))

            NullaMark {
                id: titleIcon
                size: 16
                color: root.fgMain
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                opacity: root.darkMode ? 0.92 : 0.88
            }

            Text {
                id: titleLabel
                anchors.left: titleIcon.right
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, Math.min(titleRow.naturalTitleW, titleRow.maxRowW - centerBadge.fixedContentWidth))
                elide: Text.ElideMiddle
                text: centerBadge.displayTitle
                color: root.fgMain
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }

            Rectangle {
                visible: centerBadge.dirty
                width: 6
                height: 6
                radius: 3
                anchors.left: titleLabel.right
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                color: root.fgMain
            }
        }
    }

    Row {
        id: rightControls
        anchors.right: parent.right
        anchors.rightMargin: root.compactMode ? 6 : 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.compactMode ? 4 : 8

        Rectangle {
            id: utilityGroup
            height: root.compactMode ? 26 : 32
            width: utilRow.implicitWidth + (root.compactMode ? 0 : 4)
            radius: (root.radii && root.radii.bar !== undefined) ? root.radii.bar : 6
            color: root.compactMode ? "transparent" : root.bgSurfaceElev
            border.width: root.compactMode ? 0 : 1
            border.color: root.borderControl

            Rectangle {
                visible: !root.compactMode
                anchors.top: parent.top
                anchors.topMargin: 1
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 5
                anchors.rightMargin: 5
                height: 1
                color: root.theme.sheen || (root.darkMode ? "#12ffffff" : "#80ffffff")
            }

            Row {
                id: utilRow
                anchors.centerIn: parent
                spacing: root.compactMode ? 2 : 0

                M3Button {
                    iconKind: "search"
                    iconOnly: true
                    ghost: true
                    buttonHeight: root.compactMode ? 26 : 28
                    buttonWidth: root.compactMode ? 28 : 30
                    iconSize: 15
                    radii: root.radii
                    cornerRadius: root.btnRadius
                    darkMode: root.darkMode
                    theme: root.theme
                    tooltipText: root.ui.findTip || "Find (Ctrl+F)"
                    onClicked: root.findRequested()
                }

                Rectangle {
                    visible: !root.compactMode
                    width: 1
                    height: 16
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.borderSubtle
                }

                M3Button {
                    iconKind: "gear"
                    iconOnly: true
                    ghost: true
                    buttonHeight: root.compactMode ? 26 : 28
                    buttonWidth: root.compactMode ? 28 : 30
                    iconSize: 15
                    radii: root.radii
                    cornerRadius: root.btnRadius
                    darkMode: root.darkMode
                    theme: root.theme
                    tooltipText: root.ui.settingsTip || "Settings (Ctrl+,)"
                    onClicked: root.settingsRequested()
                }

                Rectangle {
                    visible: !root.compactMode
                    width: 1
                    height: 16
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.borderSubtle
                }

                M3Button {
                    id: menuBtn
                    iconKind: "dots"
                    iconOnly: true
                    ghost: !root.menuOpened
                    activeChip: root.menuOpened
                    buttonHeight: root.compactMode ? 26 : 28
                    buttonWidth: root.compactMode ? 28 : 30
                    iconSize: 15
                    radii: root.radii
                    cornerRadius: root.btnRadius
                    darkMode: root.darkMode
                    theme: root.theme
                    tooltipText: root.ui.menuTip || "Menu"
                    onClicked: root.menuToggleRequested(rightControls.x + utilityGroup.x + utilRow.x + menuBtn.x + menuBtn.width)
                }
            }
        }

        Rectangle {
            visible: root.compactMode && root.showWindowControls
            width: 1
            height: 14
            anchors.verticalCenter: parent.verticalCenter
            color: root.borderSubtle
        }

        Rectangle {
            visible: root.showWindowControls
            height: root.compactMode ? 26 : 32
            width: winRow.implicitWidth + (root.compactMode ? 0 : 4)
            radius: (root.radii && root.radii.bar !== undefined) ? root.radii.bar : 6
            color: root.compactMode ? "transparent" : root.bgSurfaceElev
            border.width: root.compactMode ? 0 : 1
            border.color: root.borderControl

            Rectangle {
                visible: !root.compactMode
                anchors.top: parent.top
                anchors.topMargin: 1
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 5
                anchors.rightMargin: 5
                height: 1
                color: root.theme.sheen || (root.darkMode ? "#12ffffff" : "#80ffffff")
            }

            Row {
                id: winRow
                anchors.centerIn: parent
                spacing: root.compactMode ? 2 : 0

                M3Button {
                    iconKind: "minus"
                    iconOnly: true
                    ghost: true
                    buttonHeight: root.compactMode ? 26 : 28
                    buttonWidth: root.compactMode ? 28 : 30
                    iconSize: 14
                    radii: root.radii
                    cornerRadius: root.btnRadius
                    darkMode: root.darkMode
                    theme: root.theme
                    tooltipText: root.ui.minimizeTip || "Minimize"
                    onClicked: root.minimizeRequested()
                }

                Rectangle {
                    visible: !root.compactMode
                    width: 1
                    height: 16
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.borderSubtle
                }

                M3Button {
                    iconKind: root.isMaximized ? "restore" : "max"
                    iconOnly: true
                    ghost: true
                    buttonHeight: root.compactMode ? 26 : 28
                    buttonWidth: root.compactMode ? 28 : 30
                    iconSize: 14
                    radii: root.radii
                    cornerRadius: root.btnRadius
                    darkMode: root.darkMode
                    theme: root.theme
                    tooltipText: root.isMaximized ? (root.ui.restoreTip || "Restore") : (root.ui.maximizeTip || "Maximize")
                    onClicked: root.toggleMaximizeRequested()
                }

                Rectangle {
                    visible: !root.compactMode
                    width: 1
                    height: 16
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.borderSubtle
                }

                M3Button {
                    iconKind: "close"
                    iconOnly: true
                    ghost: true
                    dangerHover: true
                    buttonHeight: root.compactMode ? 26 : 28
                    buttonWidth: root.compactMode ? 28 : 30
                    iconSize: 14
                    radii: root.radii
                    cornerRadius: root.btnRadius
                    darkMode: root.darkMode
                    theme: root.theme
                    tooltipText: root.ui.closeTip || "Close"
                    onClicked: root.closeWindowRequested()
                }
            }
        }
    }

    Rectangle {
        width: parent.width
        height: 1
        anchors.bottom: parent.bottom
        color: root.borderSubtle
    }
}
