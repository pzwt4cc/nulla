import QtQuick

Rectangle {
    id: root

    property bool darkMode: true
    property var theme: ({})
    property var radii: ({})
    property var tabModel: null
    property int tabCount: 1
    property int activeIndex: 0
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
    signal newTabRequested

    readonly property int tabRadius: (radii && radii.tab !== undefined) ? radii.tab : 7
    readonly property int filletRadius: Math.min(7, Math.max(0, tabRadius))

    visible: tabCount > 1
    implicitHeight: visible ? 36 : 0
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
        x: Math.max(2, 10 - root.filletRadius)
        y: 0
        width: Math.max(0, addTabBtn.x - x - 8)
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
            spacing: 3
            leftPadding: root.filletRadius
            rightPadding: root.filletRadius

            Repeater {
                model: root.tabModel

                delegate: Item {
                    id: tabItem
                    readonly property bool isActive: index === root.activeIndex
                    readonly property bool hasFillets: isActive && root.filletRadius > 0
                    readonly property bool hovered: tabMa.containsMouse || closeBtn.hovered
                    readonly property bool isDirty: session ? session.modified : false

                    TextMetrics {
                        id: tabMetrics
                        font.pixelSize: 12
                        font.weight: tabItem.isActive ? Font.DemiBold : Font.Normal
                        text: (session && session.filePath !== "") ? session.fileName : (root.ui.untitled || "Untitled")
                    }

                    z: tabItem.isActive ? 2 : 0
                    height: parent.height
                    width: Math.min(220, Math.max(116, Math.ceil(Math.max(tabMetrics.advanceWidth, tabMetrics.width)) + 56))

                    onIsActiveChanged: {
                        if (isActive) {
                            Qt.callLater(function () {
                                if (!tabItem || !tabItem.isActive) {
                                    return;
                                }
                                const pad = root.filletRadius;
                                if (tabItem.x - pad < tabFlick.contentX) {
                                    tabFlick.contentX = Math.max(0, tabItem.x - pad);
                                } else if (tabItem.x + tabItem.width + pad > tabFlick.contentX + tabFlick.width) {
                                    tabFlick.contentX = Math.max(0, tabItem.x + tabItem.width + pad - tabFlick.width);
                                }
                            });
                        }
                    }

                    Item {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: Math.max(24, root.height - 6)

                        Item {
                            anchors.fill: parent
                            clip: true

                            Rectangle {
                                id: tabBg
                                anchors.fill: parent
                                anchors.bottomMargin: tabItem.isActive ? -root.tabRadius : 0
                                radius: root.tabRadius
                                color: tabItem.isActive ? root.bgEditor : (tabMa.pressed ? root.borderSubtle : (tabItem.hovered ? root.bgHover : "transparent"))
                                border.width: tabItem.isActive ? 1 : 0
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
                            visible: !tabItem.isActive && index !== root.activeIndex - 1
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: 1
                            height: 14
                            color: root.borderSubtle
                        }

                        Rectangle {
                            visible: tabItem.isActive
                            anchors.top: parent.top
                            anchors.topMargin: 1
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 7
                            anchors.rightMargin: 7
                            height: 1
                            color: root.theme.sheenBright || (root.darkMode ? "#16ffffff" : "#90ffffff")
                        }

                        MouseArea {
                            id: tabMa
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: function (mouse) {
                                if (mouse.button === Qt.MiddleButton) {
                                    root.tabClosed(index);
                                } else {
                                    root.tabActivated(index);
                                }
                            }
                        }

                        Row {
                            anchors.left: parent.left
                            anchors.leftMargin: 11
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
                            anchors.rightMargin: 5
                            anchors.verticalCenter: parent.verticalCenter
                            visible: tabItem.isActive || tabItem.hovered
                            iconKind: "close"
                            iconOnly: true
                            ghost: true
                            dangerHover: true
                            buttonHeight: 19
                            buttonWidth: 19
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
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        iconKind: "plus"
        iconOnly: true
        ghost: true
        buttonHeight: 28
        buttonWidth: 28
        iconSize: 15
        radii: root.radii
        cornerRadius: (root.radii && root.radii.bar !== undefined) ? root.radii.bar : 6
        darkMode: root.darkMode
        theme: root.theme
        tooltipText: root.ui.newTabTip || "New Tab (Ctrl+T)"
        onClicked: root.newTabRequested()
    }
}
