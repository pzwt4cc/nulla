import QtQuick
import QtQuick.Controls

Popup {
    id: root
    parent: Overlay.overlay

    property bool darkMode: true
    property var theme: ({})
    property var radii: ({})
    property var ui: ({})
    property int targetIndex: -1
    property int tabCount: 1
    property string filePath: ""

    property color bgSurfaceElev: "#1c1f27"
    property color bgHover: "#252934"
    property color borderSubtle: "#222630"
    property color borderControl: "#313644"
    property color fgMain: "#f0f2f6"
    property color fgGutter: "#565d6e"

    signal closeTabRequested(int index)
    signal closeOtherTabsRequested(int index)
    signal closeTabsRightRequested(int index)
    signal copyPathRequested(string path)

    function openAt(index, path, count, px, py, maxW, maxH) {
        targetIndex = index;
        filePath = path || "";
        tabCount = count;
        const menuW = Math.min(220, Math.max(120, maxW - 12));
        const menuH = Math.min(contentCol.implicitHeight + padding * 2, Math.max(80, maxH - 12));
        width = menuW;
        height = menuH;
        x = Math.max(6, Math.min(px, maxW - menuW - 6));
        y = Math.max(6, Math.min(py, maxH - menuH - 6));
        open();
    }

    width: 210
    padding: 6
    modal: true
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    Overlay.modal: Rectangle {
        color: "transparent"
    }
    enter: Transition {
        NumberAnimation { property: "opacity"; from: 0.0; to: 1.0; duration: 110; easing.type: Easing.OutCubic }
        NumberAnimation { property: "scale"; from: 0.97; to: 1.0; duration: 110; easing.type: Easing.OutCubic }
    }
    exit: Transition {
        NumberAnimation { property: "opacity"; from: 1.0; to: 0.0; duration: 85; easing.type: Easing.InQuad }
    }

    background: Rectangle {
        radius: (root.radii && root.radii.popup !== undefined) ? root.radii.popup : 7
        color: root.bgSurfaceElev
        border.width: 1
        border.color: root.borderControl
        clip: true

        Rectangle {
            anchors.top: parent.top
            anchors.topMargin: 1
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            height: 1
            color: root.theme.sheenBright || (root.darkMode ? "#14ffffff" : "#80ffffff")
        }
    }

    contentItem: Flickable {
        id: ctxFlick
        clip: true
        contentWidth: width
        contentHeight: contentCol.implicitHeight
        interactive: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: contentCol
            width: ctxFlick.width
            spacing: 2

            Repeater {
                model: [
                    {
                        label: root.ui.ctxCloseTab || "Close",
                        act: "close",
                        enabled: root.targetIndex >= 0,
                        sep: false
                    },
                    {
                        label: root.ui.ctxCloseOthers || "Close Others",
                        act: "closeOthers",
                        enabled: root.tabCount > 1 && root.targetIndex >= 0,
                        sep: false
                    },
                    {
                        label: root.ui.ctxCloseRight || "Close to the Right",
                        act: "closeRight",
                        enabled: root.targetIndex >= 0 && root.targetIndex < root.tabCount - 1,
                        sep: true
                    },
                    {
                        label: root.ui.ctxCopyPath || "Copy Path",
                        act: "copyPath",
                        enabled: root.filePath !== "",
                        sep: false
                    }
                ]

                delegate: Column {
                    width: contentCol.width
                    spacing: 2

                    Rectangle {
                        width: parent.width
                        height: 28
                        radius: (root.radii && root.radii.btn !== undefined) ? root.radii.btn : 5
                        color: !modelData.enabled ? "transparent" : (itemMa.pressed ? (root.theme.bgPressed || (root.darkMode ? "#282b34" : "#d8dce5")) : (itemMa.containsMouse ? root.bgHover : "transparent"))
                        border.width: 1
                        border.color: (modelData.enabled && itemMa.containsMouse) ? root.borderControl : "transparent"
                        Behavior on color { ColorAnimation { duration: 80; easing.type: Easing.OutQuad } }
                        Behavior on border.color { ColorAnimation { duration: 80; easing.type: Easing.OutQuad } }

                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            text: modelData.label
                            color: modelData.enabled ? root.fgMain : root.fgGutter
                            font.pixelSize: 12
                        }

                        MouseArea {
                            id: itemMa
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: modelData.enabled
                            cursorShape: modelData.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: {
                                const idx = root.targetIndex;
                                const p = root.filePath;
                                const a = modelData.act;
                                root.close();
                                if (a === "close") {
                                    root.closeTabRequested(idx);
                                } else if (a === "closeOthers") {
                                    root.closeOtherTabsRequested(idx);
                                } else if (a === "closeRight") {
                                    root.closeTabsRightRequested(idx);
                                } else if (a === "copyPath") {
                                    root.copyPathRequested(p);
                                }
                            }
                        }
                    }

                    Rectangle {
                        visible: modelData.sep
                        width: parent.width - 12
                        height: 1
                        anchors.horizontalCenter: parent.horizontalCenter
                        color: root.borderSubtle
                    }
                }
            }
        }
    }
}
