import QtQuick
import QtQuick.Controls

Rectangle {
    id: root

    property bool darkMode: true
    property var theme: ({})
    property var radii: ({})
    property bool open: false
    property bool replaceMode: false
    property bool gotoMode: false
    property bool caseSensitive: false
    property string query: ""
    property string replaceQuery: ""
    property int matchCurrent: 0
    property int matchTotal: 0
    property int totalLines: 1
    property var ui: ({})

    property color bgGutter: "#131418"
    property color bgEditor: "#16171b"
    property color bgSurfaceElev: "#181a20"
    property color borderSubtle: "#22242c"
    property color borderControl: "#2c2f38"
    property color borderFocus: "#687082"
    property color fgMain: "#eceef2"
    property color fgMuted: "#8c92a0"
    property color fgGutter: "#4a4f5c"
    property color selBg: "#2a3347"

    signal queryEdited(string text)
    signal findNextRequested(bool backward)
    signal replaceOneRequested(string replacement)
    signal replaceAllRequested(string replacement)
    signal gotoLineRequested(int lineNumber)
    signal toggleReplaceRequested
    signal closed

    readonly property int rBar: (radii && radii.bar !== undefined) ? radii.bar : 6
    readonly property int rBtn: (radii && radii.btn !== undefined) ? radii.btn : 5
    readonly property int rBtnSm: (radii && radii.btnSm !== undefined) ? radii.btnSm : 4
    readonly property color hoverFill: (theme && theme.btnFillHover) ? theme.btnFillHover : (darkMode ? "#1cffffff" : "#10000000")
    readonly property color pressFill: (theme && theme.btnFillPress) ? theme.btnFillPress : (darkMode ? "#2cffffff" : "#1b000000")
    readonly property real targetHeight: open ? (replaceMode && !gotoMode ? 86 : 46) : 0

    function iconUri(kind, col) {
        const hex = col.toString();
        let body = "";
        if (kind === "search") {
            body = '<circle cx="11" cy="11" r="6.5"/><path d="m16 16 4.5 4.5"/>';
        } else if (kind === "replace") {
            body = '<path d="M16 3h5v5"/><path d="M21 3 9 15"/><path d="M8 21H3v-5"/><path d="M3 21 15 9"/>';
        }
        if (body === "") {
            return "";
        }
        const svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="' + hex + '" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">' + body + '</svg>';
        return "data:image/svg+xml;utf8," + encodeURIComponent(svg);
    }

    function focusInput(initialText, isGoto) {
        if (isGoto) {
            findInput.text = "";
        } else if (initialText !== undefined && initialText !== "") {
            findInput.text = initialText;
        } else {
            findInput.text = root.query;
        }
        findInput.forceActiveFocus();
        findInput.selectAll();
    }

    function restoreFocus() {
        findInput.forceActiveFocus();
    }

    visible: open || height > 0.5
    implicitHeight: targetHeight
    Behavior on implicitHeight {
        NumberAnimation {
            duration: root.open ? 190 : 230
            easing.type: root.open ? Easing.OutCubic : Easing.InOutCubic
        }
    }
    height: implicitHeight
    color: bgGutter
    clip: true

    Item {
        id: findBody
        enabled: root.open
        anchors.fill: parent
        opacity: root.open ? 1 : 0
        Behavior on opacity {
            NumberAnimation {
                duration: root.open ? 150 : 210
                easing.type: root.open ? Easing.OutQuad : Easing.InOutQuad
            }
        }
        clip: true

        Item {
            id: findContainer
            anchors.left: parent.left
            anchors.right: parent.right
            height: (root.replaceMode && !root.gotoMode) ? 86 : 46
            y: root.open ? Math.min(0, findBody.height - 46) : Math.min(0, findBody.height - height)

            Item {
                id: findRowWrap
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 46

                Rectangle {
                    id: findInputBox
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.right: rightControls.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    height: 32
                    radius: root.rBar
                    color: root.bgEditor
                    border.width: 1
                    border.color: findInput.activeFocus ? root.borderFocus : (findInputMa.containsMouse ? (root.theme.borderHover || root.borderControl) : root.borderControl)
                    Behavior on border.color { ColorAnimation { duration: 90; easing.type: Easing.OutQuad } }

                    MouseArea {
                        id: findInputMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.IBeamCursor
                        onPressed: function (mouse) {
                            findInput.forceActiveFocus();
                            mouse.accepted = false;
                        }
                    }

                    Image {
                        id: searchIcon
                        visible: !root.gotoMode
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        width: 14
                        height: 14
                        sourceSize: Qt.size(28, 28)
                        smooth: true
                        source: visible ? root.iconUri("search", findInput.activeFocus ? root.fgMain : root.fgMuted) : ""
                    }

                    TextInput {
                        id: findInput
                        anchors.left: searchIcon.visible ? searchIcon.right : parent.left
                        anchors.leftMargin: searchIcon.visible ? 8 : 11
                        anchors.right: inputRightRow.left
                        anchors.rightMargin: 6
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        verticalAlignment: TextInput.AlignVCenter
                        color: root.fgMain
                        selectionColor: root.selBg
                        font.pixelSize: 13
                        clip: true
                        onTextChanged: {
                            if (!root.gotoMode) {
                                root.query = text;
                                root.queryEdited(text);
                            }
                        }
                        Keys.onPressed: function (event) {
                            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                if (root.gotoMode) {
                                    const ln = parseInt(text.trim(), 10);
                                    if (!isNaN(ln) && ln >= 1) {
                                        root.gotoLineRequested(ln);
                                    }
                                    root.closed();
                                } else {
                                    root.findNextRequested((event.modifiers & Qt.ShiftModifier) !== 0);
                                }
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Escape) {
                                root.closed();
                                event.accepted = true;
                            }
                        }

                        Text {
                            visible: findInput.text === ""
                            width: parent.width
                            elide: Text.ElideRight
                            text: root.gotoMode ? ((root.ui.gotoPlaceholderPrefix || "Go to line (1–") + root.totalLines + (root.ui.gotoPlaceholderSuffix || ")...")) : (root.ui.findPlaceholder || "Find in file...")
                            color: root.fgGutter
                            font.pixelSize: 13
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    Row {
                        id: inputRightRow
                        anchors.right: parent.right
                        anchors.rightMargin: 5
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        M3Button {
                            id: clearSearchBtn
                            visible: findInput.text !== ""
                            anchors.verticalCenter: parent.verticalCenter
                            iconKind: "close"
                            iconOnly: true
                            ghost: true
                            buttonHeight: 22
                            buttonWidth: 22
                            iconSize: 12
                            radii: root.radii
                            cornerRadius: root.rBtnSm
                            darkMode: root.darkMode
                            theme: root.theme
                            tooltipText: root.ui.clearSearchTip || "Clear"
                            onClicked: {
                                findInput.text = "";
                                findInput.forceActiveFocus();
                            }
                        }

                        M3Button {
                            id: caseBtn
                            visible: !root.gotoMode
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Aa"
                            ghost: !root.caseSensitive
                            activeChip: root.caseSensitive
                            buttonHeight: 22
                            horizontalPadding: 6
                            fontPixelSize: 11
                            radii: root.radii
                            cornerRadius: root.rBtnSm
                            darkMode: root.darkMode
                            theme: root.theme
                            tooltipText: root.ui.caseSensitiveTip || "Match Case"
                            onClicked: {
                                root.caseSensitive = !root.caseSensitive;
                                findInput.forceActiveFocus();
                            }
                        }

                        Rectangle {
                            id: matchBadge
                            visible: !root.gotoMode && root.query !== ""
                            anchors.verticalCenter: parent.verticalCenter
                            height: 22
                            width: Math.min(120, matchCountLabel.implicitWidth + 14)
                            radius: root.rBtnSm
                            color: root.matchTotal > 0 ? (root.theme.chipBg || root.bgSurfaceElev) : (root.theme.btnFillDanger || (root.darkMode ? "#26e5534b" : "#18e04840"))
                            border.width: 1
                            border.color: root.matchTotal > 0 ? (root.theme.chipBorder || root.borderSubtle) : (root.theme.danger || "#e0554d")
                            clip: true

                            Text {
                                id: matchCountLabel
                                anchors.centerIn: parent
                                width: Math.min(implicitWidth, parent.width - 10)
                                elide: Text.ElideRight
                                horizontalAlignment: Text.AlignHCenter
                                text: root.matchTotal > 0 ? (root.matchCurrent + " / " + root.matchTotal) : (root.ui.zeroFound || "0 found")
                                color: root.matchTotal > 0 ? (root.theme.chipFg || root.fgMuted) : (root.theme.danger || "#e0554d")
                                font.pixelSize: 11
                                font.weight: Font.Medium
                            }
                        }
                    }
                }

                Row {
                    id: rightControls
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    Rectangle {
                        id: findNavBox
                        visible: !root.gotoMode
                        anchors.verticalCenter: parent.verticalCenter
                        height: 32
                        width: findNavRow.implicitWidth + 4
                        radius: root.rBar
                        color: root.bgSurfaceElev
                        border.width: 1
                        border.color: root.borderControl

                        Rectangle {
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
                            id: findNavRow
                            anchors.centerIn: parent
                            spacing: 0

                            M3Button {
                                iconKind: "up"
                                iconOnly: true
                                ghost: true
                                buttonHeight: 28
                                buttonWidth: 30
                                iconSize: 14
                                radii: root.radii
                                cornerRadius: root.rBtnSm
                                darkMode: root.darkMode
                                theme: root.theme
                                tooltipText: root.ui.prevMatchTip || "Previous (Shift+Enter)"
                                onClicked: root.findNextRequested(true)
                            }

                            Rectangle {
                                width: 1
                                height: 16
                                anchors.verticalCenter: parent.verticalCenter
                                color: root.borderSubtle
                            }

                            M3Button {
                                iconKind: "chevron"
                                iconOnly: true
                                ghost: true
                                buttonHeight: 28
                                buttonWidth: 30
                                iconSize: 14
                                radii: root.radii
                                cornerRadius: root.rBtnSm
                                darkMode: root.darkMode
                                theme: root.theme
                                tooltipText: root.ui.nextMatchTip || "Next (Enter)"
                                onClicked: root.findNextRequested(false)
                            }
                        }
                    }

                    Rectangle {
                        id: replaceToggleBtn
                        visible: !root.gotoMode
                        anchors.verticalCenter: parent.verticalCenter
                        width: 32
                        height: 32
                        radius: root.rBar
                        color: root.replaceMode ? root.pressFill : (repTogMa.pressed ? root.pressFill : (repTogMa.containsMouse ? root.hoverFill : "transparent"))
                        border.width: 1
                        border.color: root.replaceMode ? root.borderControl : "transparent"
                        Behavior on color { ColorAnimation { duration: 90; easing.type: Easing.OutQuad } }
                        Behavior on border.color { ColorAnimation { duration: 90; easing.type: Easing.OutQuad } }

                        Image {
                            anchors.centerIn: parent
                            width: 14
                            height: 14
                            sourceSize: Qt.size(28, 28)
                            smooth: true
                            source: root.iconUri("replace", root.replaceMode || repTogMa.containsMouse || repTogMa.pressed ? root.fgMain : root.fgMuted)
                        }

                        MouseArea {
                            id: repTogMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.toggleReplaceRequested();
                                findInput.forceActiveFocus();
                            }
                        }

                        ToolTip {
                            visible: repTogMa.containsMouse
                            delay: 520
                            text: root.ui.toggleReplaceTip || "Toggle Replace (Ctrl+H)"
                            contentItem: Text {
                                text: root.ui.toggleReplaceTip || "Toggle Replace (Ctrl+H)"
                                color: root.theme.fgTitle || root.fgMain
                                font.pixelSize: 11
                            }
                            background: Rectangle {
                                radius: (root.radii && root.radii.popup !== undefined) ? root.radii.popup : 7
                                color: root.bgSurfaceElev
                                border.width: 1
                                border.color: root.borderControl
                            }
                        }
                    }

                    M3Button {
                        id: closeFindBtn
                        anchors.verticalCenter: parent.verticalCenter
                        iconKind: "close"
                        iconOnly: true
                        ghost: true
                        dangerHover: true
                        buttonHeight: 32
                        buttonWidth: 32
                        iconSize: 14
                        radii: root.radii
                        cornerRadius: root.rBar
                        darkMode: root.darkMode
                        theme: root.theme
                        tooltipText: root.ui.closeEscTip || "Close (Esc)"
                        onClicked: root.closed()
                    }
                }
            }

            Item {
                id: replaceRowWrap
                readonly property bool shown: root.replaceMode && !root.gotoMode
                visible: shown || root.height > (root.open ? 47 : 0.5)
                opacity: shown ? 1 : 0
                Behavior on opacity {
                    NumberAnimation {
                        duration: 140
                        easing.type: Easing.OutQuad
                    }
                }
                anchors.top: findRowWrap.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 40
                clip: true

                Rectangle {
                    id: replaceInputBox
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.right: replaceActions.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    height: 30
                    radius: root.rBar
                    color: root.bgEditor
                    border.width: 1
                    border.color: replaceInput.activeFocus ? root.borderFocus : root.borderControl
                    Behavior on border.color { ColorAnimation { duration: 90; easing.type: Easing.OutQuad } }

                    TextInput {
                        id: replaceInput
                        anchors.fill: parent
                        anchors.leftMargin: 11
                        anchors.rightMargin: 11
                        verticalAlignment: TextInput.AlignVCenter
                        color: root.fgMain
                        selectionColor: root.selBg
                        font.pixelSize: 13
                        clip: true
                        onTextChanged: root.replaceQuery = text
                        Keys.onPressed: function (event) {
                            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                root.replaceOneRequested(text);
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Escape) {
                                root.closed();
                                event.accepted = true;
                            }
                        }

                        Text {
                            visible: replaceInput.text === ""
                            width: parent.width
                            elide: Text.ElideRight
                            text: root.ui.replacePlaceholder || "Replace with..."
                            color: root.fgGutter
                            font.pixelSize: 13
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }

                Row {
                    id: replaceActions
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    M3Button {
                        id: replaceOneBtn
                        text: root.ui.replaceBtn || "Replace"
                        ghost: true
                        buttonHeight: 30
                        horizontalPadding: 11
                        fontPixelSize: 12
                        radii: root.radii
                        cornerRadius: root.rBtn
                        darkMode: root.darkMode
                        theme: root.theme
                        onClicked: root.replaceOneRequested(replaceInput.text)
                    }

                    M3Button {
                        id: replaceAllBtn
                        text: root.ui.replaceAllBtn || "All"
                        ghost: true
                        buttonHeight: 30
                        horizontalPadding: 11
                        fontPixelSize: 12
                        radii: root.radii
                        cornerRadius: root.rBtn
                        darkMode: root.darkMode
                        theme: root.theme
                        onClicked: root.replaceAllRequested(replaceInput.text)
                    }
                }
            }
        }
    }

    Rectangle {
        width: parent.width
        height: 1
        anchors.bottom: parent.bottom
        opacity: Math.min(1, root.height / 12)
        color: root.borderSubtle
    }
}
