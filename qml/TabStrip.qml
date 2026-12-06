import QtQuick

Rectangle {
    id: root

    property bool darkMode: true
    property var theme: ({})
    property var radii: ({})
    property var tabModel: null
    property int tabCount: 1
    property int activeIndex: 0
    property bool compactMode: false
    property var ui: ({})
    property color bgShell: "#0d0e11"
    property color bgEditor: "#16181e"
    property color bgHover: "#252934"
    property color borderSubtle: "#222630"
    property color borderControl: "#313644"
    property color borderHover: "#52596d"
    property color fgMain: "#f0f2f6"
    property color fgMuted: "#9ca3b4"

    signal tabActivated(int index)
    signal tabClosed(int index)
    signal tabMoved(int from, int to)
    signal tabContextRequested(int index, string filePath, real wx, real wy)
    signal newTabRequested

    readonly property int tabRadius: (radii && radii.tab !== undefined) ? radii.tab : 7
    readonly property int filletRadius: Math.min(7, Math.max(0, tabRadius))

    visible: tabCount > 1
    implicitHeight: visible ? (root.compactMode ? 26 : 36) : 0
    height: implicitHeight
    clip: true
    color: "transparent"

    Rectangle {
        width: parent.width
        height: 1
        anchors.bottom: parent.bottom
        color: root.borderSubtle
    }

    Flickable {
        id: tabFlick
        x: root.compactMode ? 0 : Math.max(2, 10 - root.filletRadius)
        y: 0
        width: Math.max(0, addTabBtn.x - x - (root.compactMode ? 4 : 8))
        height: parent.height
        contentWidth: tabRow.implicitWidth
        contentHeight: height
        clip: true
        interactive: false
        boundsBehavior: Flickable.StopAtBounds

        onWidthChanged: {
            const maxX = Math.max(0, contentWidth - width);
            if (contentX > maxX) {
                contentX = maxX;
            }
        }
        onContentWidthChanged: {
            const maxX = Math.max(0, contentWidth - width);
            if (contentX > maxX) {
                contentX = maxX;
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            onWheel: function (wheel) {
                const d = wheel.angleDelta.y !== 0 ? wheel.angleDelta.y : wheel.angleDelta.x;
                if (d !== 0) {
                    const maxX = Math.max(0, tabFlick.contentWidth - tabFlick.width);
                    tabFlick.contentX = Math.max(0, Math.min(maxX, tabFlick.contentX - (d / 120.0) * 90));
                }
                wheel.accepted = true;
            }
        }

        Row {
            id: tabRow
            height: parent.height
            spacing: root.compactMode ? 0 : 3
            leftPadding: root.compactMode ? 0 : root.filletRadius
            rightPadding: root.compactMode ? 0 : root.filletRadius

            Repeater {
                id: tabRepeater
                model: root.tabModel

                delegate: Item {
                    id: tabItem
                    readonly property bool isActive: index === root.activeIndex
                    readonly property bool hasFillets: !root.compactMode && isActive && root.filletRadius > 0
                    readonly property bool hovered: tabMa.containsMouse || closeBtn.hovered
                    readonly property bool isDirty: session ? session.modified : false
                    readonly property string tabPath: session ? session.filePath : ""

                    property bool dragging: false
                    property bool wasDragged: false
                    property real pressRowX: 0
                    property real grabOffsetX: 0
                    property real dragRowX: 0
                    readonly property real dragVisualX: dragging ? Math.max(-x, Math.min(Math.max(0, tabRow.width - width) - x, dragRowX - grabOffsetX - x)) : 0

                    TextMetrics {
                        id: tabMetrics
                        font.pixelSize: 12
                        font.weight: tabItem.isActive ? Font.DemiBold : Font.Normal
                        text: (session && session.filePath !== "") ? session.fileName : (root.ui.untitled || "Untitled")
                    }

                    z: tabItem.dragging ? 10 : (tabItem.isActive ? 2 : 0)
                    height: parent.height
                    width: root.compactMode ? Math.min(200, Math.max(96, Math.ceil(Math.max(tabMetrics.advanceWidth, tabMetrics.width)) + 48)) : Math.min(220, Math.max(116, Math.ceil(Math.max(tabMetrics.advanceWidth, tabMetrics.width)) + 56))

                    onIsActiveChanged: {
                        if (isActive) {
                            Qt.callLater(function () {
                                if (!tabItem || !tabItem.isActive) {
                                    return;
                                }
                                const pad = root.compactMode ? 0 : root.filletRadius;
                                if (tabItem.x - pad < tabFlick.contentX) {
                                    tabFlick.contentX = Math.max(0, tabItem.x - pad);
                                } else if (tabItem.x + tabItem.width + pad > tabFlick.contentX + tabFlick.width) {
                                    tabFlick.contentX = Math.max(0, tabItem.x + tabItem.width + pad - tabFlick.width);
                                }
                            });
                        }
                    }

                    Item {
                        id: tabVisual
                        x: tabItem.dragVisualX
                        width: tabItem.width
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: root.compactMode ? 1 : 0
                        height: root.compactMode ? Math.max(20, root.height - 1) : Math.max(24, root.height - 6)

                        Item {
                            anchors.fill: parent
                            clip: true

                            Rectangle {
                                id: tabBg
                                anchors.fill: parent
                                anchors.bottomMargin: (!root.compactMode && tabItem.isActive) ? -root.tabRadius : 0
                                radius: root.compactMode ? 0 : root.tabRadius
                                color: tabItem.isActive ? root.bgEditor : (tabItem.dragging || tabMa.pressed ? root.borderSubtle : (tabItem.hovered ? root.bgHover : "transparent"))
                                border.width: (!root.compactMode && tabItem.isActive) ? 1 : 0
                                border.color: root.borderSubtle
                            }
                        }

                        Rectangle {
                            visible: tabItem.hasFillets
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: root.filletRadius
                            color: root.bgEditor
                        }

                        Canvas {
                            id: leftFillet
                            visible: tabItem.hasFillets
                            x: -root.filletRadius
                            anchors.bottom: parent.bottom
                            width: root.filletRadius + 1
                            height: root.filletRadius + 1
                            onVisibleChanged: if (visible)
                                requestPaint()
                            Component.onCompleted: if (visible)
                                requestPaint()
                            Connections {
                                target: root
                                function onBgEditorChanged() {
                                    if (leftFillet.visible)
                                        leftFillet.requestPaint();
                                }
                                function onBorderSubtleChanged() {
                                    if (leftFillet.visible)
                                        leftFillet.requestPaint();
                                }
                                function onFilletRadiusChanged() {
                                    if (leftFillet.visible)
                                        leftFillet.requestPaint();
                                }
                            }
                            onPaint: {
                                const ctx = getContext("2d");
                                const r = root.filletRadius;
                                ctx.clearRect(0, 0, width, height);
                                if (!tabItem.hasFillets || r <= 0) {
                                    return;
                                }
                                ctx.fillStyle = root.bgEditor;
                                ctx.beginPath();
                                ctx.moveTo(0.5, r + 1);
                                ctx.lineTo(r + 1, r + 1);
                                ctx.lineTo(r + 1, 0.5);
                                ctx.lineTo(0.5 + r, 0.5);
                                ctx.arc(0.5, 0.5, r, 0, Math.PI * 0.5, false);
                                ctx.closePath();
                                ctx.fill();

                                ctx.strokeStyle = root.borderSubtle;
                                ctx.lineWidth = 1;
                                ctx.beginPath();
                                ctx.arc(0.5, 0.5, r, 0, Math.PI * 0.5, false);
                                ctx.stroke();
                            }
                        }

                        Canvas {
                            id: rightFillet
                            visible: tabItem.hasFillets
                            x: parent.width - 1
                            anchors.bottom: parent.bottom
                            width: root.filletRadius + 1
                            height: root.filletRadius + 1
                            onVisibleChanged: if (visible)
                                requestPaint()
                            Component.onCompleted: if (visible)
                                requestPaint()
                            Connections {
                                target: root
                                function onBgEditorChanged() {
                                    if (rightFillet.visible)
                                        rightFillet.requestPaint();
                                }
                                function onBorderSubtleChanged() {
                                    if (rightFillet.visible)
                                        rightFillet.requestPaint();
                                }
                                function onFilletRadiusChanged() {
                                    if (rightFillet.visible)
                                        rightFillet.requestPaint();
                                }
                            }
                            onPaint: {
                                const ctx = getContext("2d");
                                const r = root.filletRadius;
                                ctx.clearRect(0, 0, width, height);
                                if (!tabItem.hasFillets || r <= 0) {
                                    return;
                                }
                                ctx.fillStyle = root.bgEditor;
                                ctx.beginPath();
                                ctx.moveTo(0, r + 1);
                                ctx.lineTo(r + 0.5, r + 1);
                                ctx.lineTo(r + 0.5, r + 0.5);
                                ctx.arc(r + 0.5, 0.5, r, Math.PI * 0.5, Math.PI, false);
                                ctx.lineTo(0, 0.5);
                                ctx.closePath();
                                ctx.fill();

                                ctx.strokeStyle = root.borderSubtle;
                                ctx.lineWidth = 1;
                                ctx.beginPath();
                                ctx.arc(r + 0.5, 0.5, r, Math.PI * 0.5, Math.PI, false);
                                ctx.stroke();
                            }
                        }

                        Rectangle {
                            visible: !tabItem.dragging && (root.compactMode || (!tabItem.isActive && index !== root.activeIndex - 1))
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: 1
                            height: root.compactMode ? parent.height : 14
                            color: root.borderSubtle
                        }

                        Rectangle {
                            visible: !root.compactMode && tabItem.isActive
                            anchors.top: parent.top
                            anchors.topMargin: 1
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 7
                            anchors.rightMargin: 7
                            height: 1
                            color: root.theme.sheenBright || (root.darkMode ? "#16ffffff" : "#90ffffff")
                        }

                        Rectangle {
                            visible: root.compactMode && tabItem.isActive
                            anchors.bottom: parent.bottom
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 2
                            color: root.theme.accent || root.fgMain
                        }

                        MouseArea {
                            id: tabMa
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                            cursorShape: tabItem.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                            onPressed: function (mouse) {
                                tabItem.wasDragged = false;
                                tabItem.dragging = false;
                                if (mouse.button === Qt.LeftButton) {
                                    const rowX = tabMa.mapToItem(tabRow, mouse.x, 0).x;
                                    tabItem.pressRowX = rowX;
                                    tabItem.grabOffsetX = rowX - tabItem.x;
                                    tabItem.dragRowX = rowX;
                                }
                            }
                            onPositionChanged: function (mouse) {
                                if ((mouse.buttons & Qt.LeftButton) === 0 || root.tabCount <= 1) {
                                    return;
                                }
                                const rowX = tabMa.mapToItem(tabRow, mouse.x, 0).x;
                                if (!tabItem.dragging) {
                                    if (Math.abs(rowX - tabItem.pressRowX) > 6) {
                                        tabItem.dragging = true;
                                        tabItem.wasDragged = true;
                                        if (!tabItem.isActive) {
                                            root.tabActivated(index);
                                        }
                                    } else {
                                        return;
                                    }
                                }
                                tabItem.dragRowX = rowX;
                                const dragCenter = (rowX - tabItem.grabOffsetX) + tabItem.width * 0.5;
                                if (index > 0) {
                                    const prev = tabRepeater.itemAt(index - 1);
                                    if (prev && dragCenter < prev.x + prev.width * 0.5) {
                                        root.tabMoved(index, index - 1);
                                        return;
                                    }
                                }
                                if (index < root.tabCount - 1) {
                                    const next = tabRepeater.itemAt(index + 1);
                                    if (next && dragCenter > next.x + next.width * 0.5) {
                                        root.tabMoved(index, index + 1);
                                    }
                                }
                            }
                            onReleased: tabItem.dragging = false
                            onCanceled: tabItem.dragging = false
                            onClicked: function (mouse) {
                                if (mouse.button === Qt.MiddleButton) {
                                    root.tabClosed(index);
                                } else if (mouse.button === Qt.RightButton) {
                                    const pos = tabMa.mapToItem(null, mouse.x, mouse.y);
                                    root.tabContextRequested(index, tabItem.tabPath, pos.x, pos.y);
                                } else if (!tabItem.wasDragged) {
                                    root.tabActivated(index);
                                }
                                tabItem.wasDragged = false;
                            }
                        }

                        Row {
                            anchors.left: parent.left
                            anchors.leftMargin: root.compactMode ? 9 : 11
                            anchors.right: closeBtn.left
                            anchors.rightMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 7

                            Rectangle {
                                visible: tabItem.isDirty
                                width: 6
                                height: 6
                                radius: 3
                                anchors.verticalCenter: parent.verticalCenter
                                color: root.fgMain
                            }

                            Text {
                                id: labelText
                                width: Math.max(20, parent.width - (tabItem.isDirty ? 13 : 0))
                                elide: Text.ElideMiddle
                                text: (session && session.filePath !== "") ? session.fileName : (root.ui.untitled || "Untitled")
                                color: tabItem.isActive || tabItem.hovered ? root.fgMain : root.fgMuted
                                font.pixelSize: 12
                                font.weight: tabItem.isActive ? Font.DemiBold : Font.Normal
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        M3Button {
                            id: closeBtn
                            anchors.right: parent.right
                            anchors.rightMargin: root.compactMode ? 4 : 5
                            anchors.verticalCenter: parent.verticalCenter
                            visible: tabItem.isActive || tabItem.hovered
                            iconKind: "close"
                            iconOnly: true
                            ghost: true
                            dangerHover: true
                            buttonHeight: root.compactMode ? 18 : 19
                            buttonWidth: root.compactMode ? 18 : 19
                            iconSize: 10
                            radii: root.radii
                            cornerRadius: (root.radii && root.radii.btnSm !== undefined) ? root.radii.btnSm : 4
                            darkMode: root.darkMode
                            theme: root.theme
                            onClicked: root.tabClosed(index)
                        }
                    }
                }
            }
        }
    }

    M3Button {
        id: addTabBtn
        anchors.right: parent.right
        anchors.rightMargin: root.compactMode ? 6 : 10
        anchors.verticalCenter: parent.verticalCenter
        iconKind: "plus"
        iconOnly: true
        ghost: true
        buttonHeight: root.compactMode ? 22 : 28
        buttonWidth: root.compactMode ? 22 : 28
        iconSize: Math.max(13, root.compactMode ? 13 : 15)
        radii: root.radii
        cornerRadius: (root.radii && root.radii.bar !== undefined) ? root.radii.bar : 6
        darkMode: root.darkMode
        theme: root.theme
        tooltipText: root.ui.newTabTip || "New Tab (Ctrl+T)"
        onClicked: root.newTabRequested()
    }
}
