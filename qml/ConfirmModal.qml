import QtQuick

Item {
    id: root

    property bool open: false
    property bool darkMode: true
    property var theme: ({})
    property var radii: ({})
    property bool errorOnly: false
    property bool confirmOnly: false
    property bool dangerConfirm: false
    property bool inputMode: false
    property string inputText: ""
    property string inputPlaceholder: ""
    property string confirmText: ""
    property string title: ""
    property string message: ""
    property var ui: ({})

    signal cancelled
    signal discarded
    signal saved
    signal confirmed(string value)

    visible: open || opacity > 0.01
    focus: open
    enabled: root.open
    anchors.fill: parent
    z: 200
    opacity: open ? 1 : 0
    Behavior on opacity {
        NumberAnimation {
            duration: root.open ? 130 : 100
            easing.type: Easing.OutCubic
        }
    }

    onOpenChanged: {
        if (open) {
            if (inputMode) {
                nameInput.text = inputText;
                nameInput.forceActiveFocus();
                const dot = nameInput.text.lastIndexOf(".");
                if (dot > 0) {
                    nameInput.select(0, dot);
                } else {
                    nameInput.selectAll();
                }
            } else {
                forceActiveFocus();
            }
        }
    }

    Keys.onPressed: function (event) {
        if (event.key === Qt.Key_Escape) {
            root.cancelled();
        } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !root.inputMode && !root.dangerConfirm) {
            if (root.errorOnly) {
                root.cancelled();
            } else if (root.confirmOnly) {
                root.confirmed("");
            } else {
                root.saved();
            }
        }
        event.accepted = true;
    }

    Rectangle {
        anchors.fill: parent
        color: theme.scrim || (darkMode ? "#9608090c" : "#66101216")
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.open
        hoverEnabled: true
        acceptedButtons: Qt.AllButtons
        onClicked: root.cancelled()
        onWheel: function (wheel) {
            wheel.accepted = true;
        }
    }

    Rectangle {
        id: card
        width: Math.max(0, Math.min(parent.width - 48, 396))
        height: Math.max(0, Math.min(parent.height - 40, contentCol.implicitHeight + 40))
        anchors.centerIn: parent
        radius: (root.radii && root.radii.modal !== undefined) ? root.radii.modal : 12
        color: theme.bgCard || (darkMode ? "#17191e" : "#ffffff")
        border.width: 1
        border.color: theme.borderControl || (darkMode ? "#2c303a" : "#cfd4df")
        clip: true
        scale: root.open ? 1.0 : 0.97
        Behavior on scale {
            NumberAnimation {
                duration: root.open ? 140 : 100
                easing.type: Easing.OutCubic
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.AllButtons
            onWheel: function (wheel) {
                wheel.accepted = true;
            }
        }

        Rectangle {
            anchors.top: parent.top
            anchors.topMargin: 1
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            height: 1
            color: theme.sheenBright || (darkMode ? "#14ffffff" : "#90ffffff")
        }

        Column {
            id: contentCol
            anchors.fill: parent
            anchors.margins: 20
            spacing: 10

            Text {
                text: root.title
                color: theme.fgTitle || (darkMode ? "#eceef2" : "#14161a")
                font.pixelSize: 15
                font.weight: Font.DemiBold
                width: parent.width
                wrapMode: Text.WordWrap
            }

            Flickable {
                id: msgFlick
                visible: root.message !== ""
                width: parent.width
                height: visible ? Math.min(msgText.implicitHeight, Math.max(48, root.height - 260)) : 0
                contentWidth: width
                contentHeight: msgText.implicitHeight
                clip: true
                interactive: contentHeight > height
                boundsBehavior: Flickable.StopAtBounds

                Text {
                    id: msgText
                    text: root.message
                    color: theme.fgMuted || (darkMode ? "#8f96a4" : "#5e6573")
                    font.pixelSize: 13
                    lineHeight: 1.35
                    width: msgFlick.width
                    wrapMode: Text.WordWrap
                }
            }

            Rectangle {
                visible: root.inputMode
                width: parent.width
                height: 34
                radius: (root.radii && root.radii.btn !== undefined) ? root.radii.btn : 6
                color: theme.bgInput || (darkMode ? "#111317" : "#f2f4f8")
                border.width: 1
                border.color: nameInput.activeFocus ? (theme.borderFocus || (darkMode ? "#6e768b" : "#687183")) : (theme.borderControl || (darkMode ? "#2c303a" : "#cfd4df"))
                clip: true

                TextInput {
                    id: nameInput
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    verticalAlignment: TextInput.AlignVCenter
                    color: theme.fgMain || (darkMode ? "#f0f2f6" : "#14161a")
                    selectionColor: theme.selBg || (darkMode ? "#2e3d59" : "#cde0ff")
                    selectedTextColor: theme.fgMain || (darkMode ? "#f0f2f6" : "#14161a")
                    font.pixelSize: 13
                    selectByMouse: true
                    Keys.onPressed: function (event) {
                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            const v = nameInput.text.trim();
                            if (v !== "") {
                                root.confirmed(v);
                            }
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Escape) {
                            root.cancelled();
                            event.accepted = true;
                        }
                    }

                    Text {
                        visible: nameInput.text === ""
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        elide: Text.ElideRight
                        text: root.inputPlaceholder
                        color: theme.fgGutter || (darkMode ? "#565d6e" : "#8c93a3")
                        font.pixelSize: 13
                    }
                }
            }

            Item {
                width: 1
                height: 8
            }

            Row {
                anchors.right: parent.right
                spacing: 8

                M3Button {
                    visible: !root.errorOnly
                    text: root.ui.btnCancel || "Cancel"
                    ghost: true
                    darkMode: root.darkMode
                    theme: root.theme
                    buttonHeight: 32
                    cornerRadius: (root.radii && root.radii.btnLg !== undefined) ? root.radii.btnLg : 9
                    horizontalPadding: 12
                    onClicked: root.cancelled()
                }

                M3Button {
                    visible: !root.errorOnly && !root.confirmOnly
                    text: root.ui.btnDiscard || "Discard"
                    elevated: true
                    darkMode: root.darkMode
                    theme: root.theme
                    dangerHover: true
                    buttonHeight: 32
                    cornerRadius: (root.radii && root.radii.btnLg !== undefined) ? root.radii.btnLg : 9
                    horizontalPadding: 12
                    onClicked: root.discarded()
                }

                M3Button {
                    text: root.errorOnly ? (root.ui.btnOk || "OK") : (root.confirmOnly ? (root.confirmText || root.ui.btnOk || "OK") : (root.ui.btnSave || "Save"))
                    darkMode: root.darkMode
                    theme: root.theme
                    primaryFill: !(root.confirmOnly && root.dangerConfirm)
                    elevated: root.confirmOnly && root.dangerConfirm
                    dangerHover: root.confirmOnly && root.dangerConfirm
                    buttonHeight: 32
                    cornerRadius: (root.radii && root.radii.btnLg !== undefined) ? root.radii.btnLg : 9
                    horizontalPadding: 14
                    onClicked: {
                        if (root.errorOnly) {
                            root.cancelled();
                        } else if (root.confirmOnly) {
                            if (root.inputMode) {
                                const v = nameInput.text.trim();
                                if (v !== "") {
                                    root.confirmed(v);
                                }
                            } else {
                                root.confirmed("");
                            }
                        } else {
                            root.saved();
                        }
                    }
                }
            }
        }
    }
}
