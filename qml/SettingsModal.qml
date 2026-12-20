import QtQuick
import QtQuick.Controls

Item {
    id: root

    property bool open: false
    property bool darkMode: true
    property var theme: ({})
    property var radii: ({})
    readonly property int rModal: (radii && radii.modal !== undefined) ? radii.modal : 12
    readonly property int rBox: (radii && radii.box !== undefined) ? radii.box : 10
    readonly property int rThemeCard: (radii && radii.themeCard !== undefined) ? radii.themeCard : 12
    readonly property int rThemeMini: (radii && radii.themeMini !== undefined) ? radii.themeMini : 8
    readonly property int rPopup: (radii && radii.popup !== undefined) ? radii.popup : 7
    readonly property int rBtnMd: (radii && radii.btnMd !== undefined) ? radii.btnMd : 8
    readonly property int rBtnLg: (radii && radii.btnLg !== undefined) ? radii.btnLg : 9
    property var backend: null
    property var ui: ({})
    property int activeSettingsTab: 0
    property bool mounted: false
    readonly property var updater: backend ? backend.updater : null
    readonly property int updStatus: updater ? updater.status : 0
    readonly property bool dropdownOpen: langDd.popupOpened || fontDd.popupOpened || uiFontDd.popupOpened
    readonly property int fontDelta: card.width >= 700 ? 2 : (card.width >= 600 ? 1 : 0)
    readonly property color bgCard: theme.bgCard || (darkMode ? "#17191e" : "#ffffff")
    readonly property color bgGroup: theme.bgGroup || (darkMode ? "#131418" : "#f7f8fa")
    readonly property color bgInput: theme.bgInput || (darkMode ? "#1a1c22" : "#eceef3")
    readonly property color bgHover: theme.bgHover || (darkMode ? "#252934" : "#e2e5ed")
    readonly property color bgPressed: theme.bgPressed || (darkMode ? "#282b34" : "#d8dce5")
    readonly property color bgSurfaceElev: theme.bgSurfaceElev || (darkMode ? "#1c1f27" : "#ffffff")
    readonly property color borderGroup: theme.borderGroup || (darkMode ? "#262831" : "#dfe2ea")
    readonly property color borderDivider: theme.borderDivider || (darkMode ? "#20222a" : "#e7e9f0")
    readonly property color borderControl: theme.borderControl || (darkMode ? "#313644" : "#c6ccd8")
    readonly property color borderHover: theme.borderHover || (darkMode ? "#4d5466" : "#9aa2b4")
    readonly property color fgTitle: theme.fgTitle || (darkMode ? "#eceef2" : "#14161a")
    readonly property color fgLabel: theme.fgLabel || (darkMode ? "#d8dce4" : "#1f2228")
    readonly property color fgSub: theme.fgSub || (darkMode ? "#787f8e" : "#6a7180")
    readonly property color accentCol: theme.accent || (darkMode ? "#7aa2f7" : "#2563eb")
    readonly property color chipBgCol: theme.chipBg || (darkMode ? "#293245" : "#e3ebfa")
    readonly property color chipBorderCol: theme.chipBorder || (darkMode ? "#44577a" : "#b7c9ec")
    readonly property color chipFgCol: theme.chipFg || (darkMode ? "#f3f6fc" : "#153672")

    signal closed
    signal updateRestartRequested

    component SectionLabel: Text {
        color: root.fgSub
        font.pixelSize: 10 + root.fontDelta
        font.weight: Font.DemiBold
        font.letterSpacing: 0.8
    }

    component RowDivider: Rectangle {
        width: parent ? parent.width - 24 : 0
        height: 1
        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
        color: root.borderDivider
    }

    component StepperControl: Rectangle {
        id: stepper

        property string valueText: "100%"
        property string resetTip: ""

        signal decrementClicked
        signal resetClicked
        signal incrementClicked

        height: 30
        width: stepperRow.implicitWidth + 4
        radius: root.rBox
        color: root.bgInput
        border.width: 1
        border.color: root.borderGroup

        Row {
            id: stepperRow

            anchors.centerIn: parent
            spacing: 0

            M3Button {
                iconKind: "minus"
                iconOnly: true
                ghost: true
                darkMode: root.darkMode
                theme: root.theme
                buttonHeight: 26
                buttonWidth: 28
                cornerRadius: root.rBtnLg
                onClicked: stepper.decrementClicked()
            }

            Rectangle {
                width: 1
                height: 14
                anchors.verticalCenter: parent.verticalCenter
                color: root.borderDivider
            }

            M3Button {
                text: stepper.valueText
                ghost: true
                fontPixelSize: 12 + root.fontDelta
                darkMode: root.darkMode
                theme: root.theme
                buttonHeight: 26
                horizontalPadding: 12
                cornerRadius: root.rBtnLg
                tooltipText: stepper.resetTip
                onClicked: stepper.resetClicked()
            }

            Rectangle {
                width: 1
                height: 14
                anchors.verticalCenter: parent.verticalCenter
                color: root.borderDivider
            }

            M3Button {
                iconKind: "plus"
                iconOnly: true
                ghost: true
                darkMode: root.darkMode
                theme: root.theme
                buttonHeight: 26
                buttonWidth: 28
                cornerRadius: root.rBtnLg
                onClicked: stepper.incrementClicked()
            }
        }
    }

    component SettingDropdown: Rectangle {
        id: dd

        property var itemsModel: []
        property string currentValue: ""
        property string displayText: ""
        property string idKey: ""
        property string labelKey: ""
        property bool fontPreview: false
        property int popupWidth: width + 20
        property string searchPrefix: ""
        readonly property bool popupOpened: ddPopup.opened

        signal itemSelected(var itemData)

        function closePopup() {
            if (ddPopup.opened)
                ddPopup.close();
        }

        function itemValue(itemData) {
            return idKey !== "" ? itemData[idKey] : itemData;
        }

        function itemLabel(itemData) {
            return labelKey !== "" ? itemData[labelKey] : itemData;
        }

        function jumpToPrefix(ch) {
            if (!itemsModel || itemsModel.length === 0)
                return;
            searchPrefix = searchPrefix + ch.toLowerCase();
            prefixResetTimer.restart();
            for (let i = 0; i < itemsModel.length; i++) {
                const lbl = String(itemLabel(itemsModel[i])).toLowerCase();
                if (lbl.indexOf(searchPrefix) === 0) {
                    ddList.positionViewAtIndex(i, ListView.Contain);
                    return;
                }
            }
            if (searchPrefix.length > 1) {
                searchPrefix = ch.toLowerCase();
                for (let j = 0; j < itemsModel.length; j++) {
                    const lbl2 = String(itemLabel(itemsModel[j])).toLowerCase();
                    if (lbl2.indexOf(searchPrefix) === 0) {
                        ddList.positionViewAtIndex(j, ListView.Contain);
                        return;
                    }
                }
            }
        }

        height: 30
        radius: root.rBox
        color: ddPopup.opened ? root.bgPressed : (ddMa.pressed ? root.bgPressed : (ddMa.containsMouse ? root.bgHover : root.bgInput))
        border.width: 1
        border.color: (ddPopup.opened || ddMa.containsMouse) ? root.borderHover : root.borderGroup

        Behavior on color {
            ColorAnimation {
                duration: 85
            }
        }

        Behavior on border.color {
            ColorAnimation {
                duration: 85
            }
        }

        Timer {
            id: prefixResetTimer

            interval: 650
            onTriggered: dd.searchPrefix = ""
        }

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 11
            anchors.right: ddChevron.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: dd.displayText
            color: root.fgTitle
            font.pixelSize: 12 + root.fontDelta
            font.weight: Font.Medium
            elide: Text.ElideRight
        }

        Canvas {
            id: ddChevron

            property color strokeColor: root.fgSub
            property bool up: ddPopup.opened

            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            width: 10
            height: 6
            onStrokeColorChanged: requestPaint()
            onUpChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                ctx.strokeStyle = strokeColor;
                ctx.lineWidth = 1.5;
                ctx.lineCap = "round";
                ctx.lineJoin = "round";
                ctx.beginPath();
                if (up) {
                    ctx.moveTo(1.5, 4.5);
                    ctx.lineTo(5, 1.5);
                    ctx.lineTo(8.5, 4.5);
                } else {
                    ctx.moveTo(1.5, 1.5);
                    ctx.lineTo(5, 4.5);
                    ctx.lineTo(8.5, 1.5);
                }
                ctx.stroke();
            }
        }

        MouseArea {
            id: ddMa

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (ddPopup.opened)
                    ddPopup.close();
                else
                    ddPopup.open();
            }
        }

        Popup {
            id: ddPopup

            x: parent.width - width
            y: parent.height + 5
            width: dd.popupWidth
            padding: 5
            margins: 8
            modal: true
            focus: true
            closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
            onClosed: {
                dd.searchPrefix = "";
                if (root.open)
                    root.forceActiveFocus();
            }
            onOpened: {
                dd.searchPrefix = "";
                if (dd.itemsModel) {
                    for (let i = 0; i < dd.itemsModel.length; i++) {
                        if (dd.itemValue(dd.itemsModel[i]) === dd.currentValue) {
                            ddList.positionViewAtIndex(i, ListView.Contain);
                            break;
                        }
                    }
                }
            }

            Overlay.modal: Rectangle {
                color: "transparent"
            }

            enter: Transition {
                NumberAnimation {
                    property: "opacity"
                    from: 0.0
                    to: 1.0
                    duration: 110
                    easing.type: Easing.OutCubic
                }

                NumberAnimation {
                    property: "scale"
                    from: 0.97
                    to: 1.0
                    duration: 110
                    easing.type: Easing.OutCubic
                }
            }

            exit: Transition {
                NumberAnimation {
                    property: "opacity"
                    from: 1.0
                    to: 0.0
                    duration: 85
                    easing.type: Easing.InQuad
                }
            }

            background: Rectangle {
                radius: root.rBox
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

            contentItem: ListView {
                id: ddList

                focus: true
                implicitWidth: ddPopup.width - ddPopup.padding * 2
                implicitHeight: Math.min(248, contentHeight, Math.max(88, root.height - 32))
                clip: true
                spacing: 2
                boundsBehavior: Flickable.StopAtBounds
                model: dd.itemsModel
                Keys.onPressed: function (event) {
                    if (event.key === Qt.Key_Escape) {
                        ddPopup.close();
                        event.accepted = true;
                    } else if (event.text && event.text.length === 1 && event.text.trim() !== "") {
                        dd.jumpToPrefix(event.text);
                        event.accepted = true;
                    }
                }

                ScrollBar.vertical: ScrollBar {
                    policy: ScrollBar.AsNeeded
                    width: 5

                    contentItem: Rectangle {
                        implicitWidth: 3
                        radius: 2
                        color: root.theme.scrollHover || (root.darkMode ? "#454b5a" : "#b8beca")
                    }
                }

                delegate: Rectangle {
                    required property var modelData
                    readonly property bool isCurrent: dd.itemValue(modelData) === dd.currentValue

                    width: ddList.width - 4
                    height: 30
                    radius: root.rPopup
                    color: isCurrent ? root.chipBgCol : (itemMa.pressed ? root.bgPressed : (itemMa.containsMouse ? root.bgHover : "transparent"))
                    border.width: 1
                    border.color: isCurrent ? root.chipBorderCol : (itemMa.containsMouse ? root.borderControl : "transparent")

                    Text {
                        objectName: dd.fontPreview ? "fontPreviewText" : ""
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.right: activeDot.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: dd.itemLabel(parent.modelData)
                        color: parent.isCurrent ? root.chipFgCol : root.fgTitle
                        font.family: dd.fontPreview ? String(parent.modelData) : Qt.application.font.family
                        font.pixelSize: 12 + root.fontDelta
                        font.weight: parent.isCurrent ? Font.DemiBold : Font.Normal
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        id: activeDot

                        visible: parent.isCurrent
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        width: 6
                        height: 6
                        radius: 3
                        color: root.accentCol
                    }

                    MouseArea {
                        id: itemMa

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            dd.itemSelected(parent.modelData);
                            ddPopup.close();
                        }
                    }
                }
            }
        }
    }

    function checkIconUri(col) {
        const hex = col.toString();
        const svg = "<svg xmlns=\"http:\x2f\x2fwww.w3.org\x2f2000\x2fsvg\" viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"" + hex + "\" stroke-width=\"2.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"><path d=\"M5 12.5 9.5 17 19 7.5\"/></svg>";
        return "data:image/svg+xml;utf8," + encodeURIComponent(svg);
    }

    function closeDropdown() {
        langDd.closePopup();
        fontDd.closePopup();
        uiFontDd.closePopup();
    }

    function formattedLastCheck() {
        if (!updater || updater.lastCheckEpoch <= 0)
            return "";
        return Qt.formatDateTime(new Date(updater.lastCheckEpoch * 1000), Qt.DefaultLocaleShortDate);
    }

    function currentUiLanguageName() {
        if (!backend || !backend.uiLanguagesModel)
            return "English";
        const m = backend.uiLanguagesModel;
        for (let i = 0; i < m.length; i++) {
            if (m[i].id === backend.uiLanguage)
                return m[i].name;
        }
        return backend.uiLanguage || "English";
    }

    Component.onCompleted: {
        mounted = true;
        if (activeSettingsTab > 2 || activeSettingsTab < 0)
            activeSettingsTab = 0;
        if (open) {
            cardFlick.contentY = 0;
            forceActiveFocus();
        }
    }

    onOpenChanged: {
        if (open) {
            if (activeSettingsTab > 2 || activeSettingsTab < 0)
                activeSettingsTab = 0;
            cardFlick.contentY = 0;
            forceActiveFocus();
        } else {
            closeDropdown();
        }
    }

    onActiveSettingsTabChanged: {
        cardFlick.contentY = 0;
        closeDropdown();
        if (open)
            tabFadeAnim.restart();
    }

    visible: open || opacity > 0.01
    focus: open
    enabled: root.open
    anchors.fill: parent
    z: 150
    opacity: (open && mounted) ? 1 : 0

    Behavior on opacity {
        NumberAnimation {
            duration: root.open ? 130 : 100
            easing.type: Easing.OutCubic
        }
    }

    Keys.onPressed: function (event) {
        if (!root.dropdownOpen) {
            if (event.key === Qt.Key_1) {
                root.activeSettingsTab = 0;
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_2) {
                root.activeSettingsTab = 1;
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_3) {
                root.activeSettingsTab = 2;
                event.accepted = true;
                return;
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
        onClicked: root.closed()
        onWheel: function (wheel) {
            wheel.accepted = true;
        }
    }

    Rectangle {
        id: card

        width: Math.max(0, Math.min(parent.width - 40, Math.min(760, Math.max(580, Math.round(parent.width * 0.48)))))
        height: Math.max(0, Math.min(parent.height - 40, Math.min(680, Math.max(520, Math.round(parent.height * 0.76)))))
        anchors.centerIn: parent
        radius: root.rModal
        color: root.bgCard
        border.width: 1
        border.color: root.borderControl
        clip: true
        scale: (root.open && root.mounted) ? 1.0 : 0.97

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

        Item {
            id: headerBar

            anchors.top: parent.top
            anchors.topMargin: 14
            anchors.left: parent.left
            anchors.leftMargin: 18
            anchors.right: parent.right
            anchors.rightMargin: 18
            height: 36

            Text {
                anchors.left: parent.left
                anchors.right: settingsTabsBox.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                text: root.ui.settingsTitle || "Settings"
                color: root.fgTitle
                font.pixelSize: 15 + root.fontDelta
                font.weight: Font.DemiBold
            }

            Rectangle {
                id: settingsTabsBox

                anchors.right: closeSettingsBtn.left
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                height: 36
                width: settingsTabsRow.implicitWidth + 6
                radius: root.rBox
                color: root.bgInput
                border.width: 1
                border.color: root.borderGroup

                TextMetrics {
                    id: tabTm0

                    font.pixelSize: 13 + root.fontDelta
                    font.weight: Font.DemiBold
                    text: root.ui.tabGeneral || "General"
                }

                TextMetrics {
                    id: tabTm1

                    font.pixelSize: 13 + root.fontDelta
                    font.weight: Font.DemiBold
                    text: root.ui.tabTheme || "Theme"
                }

                TextMetrics {
                    id: tabTm2

                    font.pixelSize: 13 + root.fontDelta
                    font.weight: Font.DemiBold
                    text: root.ui.tabUpdates || "Updates"
                }

                Row {
                    id: settingsTabsRow

                    anchors.centerIn: parent
                    spacing: 2

                    M3Button {
                        text: tabTm0.text
                        ghost: root.activeSettingsTab !== 0
                        activeChip: root.activeSettingsTab === 0
                        fontPixelSize: 13 + root.fontDelta
                        darkMode: root.darkMode
                        theme: root.theme
                        radii: root.radii
                        buttonHeight: 30
                        buttonWidth: Math.ceil(Math.max(tabTm0.advanceWidth, tabTm0.width)) + 24
                        horizontalPadding: 12
                        cornerRadius: root.rBtnMd
                        onClicked: root.activeSettingsTab = 0
                    }

                    M3Button {
                        text: tabTm1.text
                        ghost: root.activeSettingsTab !== 1
                        activeChip: root.activeSettingsTab === 1
                        fontPixelSize: 13 + root.fontDelta
                        darkMode: root.darkMode
                        theme: root.theme
                        radii: root.radii
                        buttonHeight: 30
                        buttonWidth: Math.ceil(Math.max(tabTm1.advanceWidth, tabTm1.width)) + 24
                        horizontalPadding: 12
                        cornerRadius: root.rBtnMd
                        onClicked: root.activeSettingsTab = 1
                    }

                    M3Button {
                        text: tabTm2.text
                        ghost: root.activeSettingsTab !== 2
                        activeChip: root.activeSettingsTab === 2
                        showDot: root.updStatus === 3 || root.updStatus === 5
                        fontPixelSize: 13 + root.fontDelta
                        darkMode: root.darkMode
                        theme: root.theme
                        radii: root.radii
                        buttonHeight: 30
                        buttonWidth: Math.ceil(Math.max(tabTm2.advanceWidth, tabTm2.width)) + 24 + (showDot ? 12 : 0)
                        horizontalPadding: 12
                        cornerRadius: root.rBtnMd
                        onClicked: root.activeSettingsTab = 2
                    }
                }
            }

            M3Button {
                id: closeSettingsBtn

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                iconKind: "close"
                iconOnly: true
                ghost: true
                darkMode: root.darkMode
                theme: root.theme
                radii: root.radii
                buttonHeight: 32
                cornerRadius: root.rBtnLg
                tooltipText: root.ui.closeEscTip || "Close (Esc)"
                onClicked: root.closed()
            }
        }

        Rectangle {
            id: topDivider

            anchors.top: headerBar.bottom
            anchors.topMargin: 12
            anchors.left: parent.left
            anchors.leftMargin: 18
            anchors.right: parent.right
            anchors.rightMargin: 18
            height: 1
            color: root.borderDivider
        }

        Flickable {
            id: cardFlick

            anchors.top: topDivider.bottom
            anchors.topMargin: 12
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 14
            anchors.left: parent.left
            anchors.right: parent.right
            contentWidth: width
            contentHeight: mainCol.implicitHeight + 6
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            clip: true

            NumberAnimation {
                id: tabFadeAnim

                target: mainCol
                property: "opacity"
                from: 0.65
                to: 1.0
                duration: 100
                easing.type: Easing.OutCubic
            }

            Column {
                id: mainCol

                x: 18
                y: 2
                width: cardFlick.width - 36
                spacing: 14

                Column {
                    visible: root.activeSettingsTab === 0
                    width: parent.width
                    spacing: 12

                    SectionLabel {
                        text: root.ui.secAppearance || "APPEARANCE"
                    }

                    Rectangle {
                        width: parent.width
                        height: appearanceCol.implicitHeight
                        radius: root.rBox
                        color: root.bgGroup
                        border.width: 1
                        border.color: root.borderGroup

                        Column {
                            id: appearanceCol

                            width: parent.width
                            spacing: 0

                            Item {
                                width: parent.width
                                height: 46

                                Text {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.right: langDd.left
                                    anchors.rightMargin: 10
                                    elide: Text.ElideRight
                                    text: root.ui.lblUiLanguage || "Language"
                                    color: root.fgLabel
                                    font.pixelSize: 13 + root.fontDelta
                                }

                                SettingDropdown {
                                    id: langDd

                                    anchors.right: parent.right
                                    anchors.rightMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 176 + root.fontDelta * 12
                                    popupWidth: 196 + root.fontDelta * 12
                                    itemsModel: root.backend ? root.backend.uiLanguagesModel : []
                                    currentValue: root.backend ? root.backend.uiLanguage : "en"
                                    displayText: root.currentUiLanguageName()
                                    idKey: "id"
                                    labelKey: "name"
                                    onItemSelected: function (itemData) {
                                        if (root.backend)
                                            root.backend.uiLanguage = itemData.id;
                                    }
                                }
                            }

                            RowDivider {}

                            Item {
                                width: parent.width
                                height: 46

                                Text {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.right: viewModeBox.left
                                    anchors.rightMargin: 10
                                    elide: Text.ElideRight
                                    text: root.ui.lblViewMode || "View mode"
                                    color: root.fgLabel
                                    font.pixelSize: 13 + root.fontDelta
                                }

                                Rectangle {
                                    id: viewModeBox

                                    anchors.right: parent.right
                                    anchors.rightMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    height: 30
                                    width: layoutRow.implicitWidth + 4
                                    radius: root.rBox
                                    color: root.bgInput
                                    border.width: 1
                                    border.color: root.borderGroup

                                    Row {
                                        id: layoutRow

                                        anchors.centerIn: parent
                                        spacing: 2

                                        M3Button {
                                            text: root.ui.layoutMinimal || "Minimal"
                                            ghost: !(root.backend && root.backend.layoutMode === 0)
                                            activeChip: !!(root.backend && root.backend.layoutMode === 0)
                                            fontPixelSize: 12 + root.fontDelta
                                            darkMode: root.darkMode
                                            theme: root.theme
                                            buttonHeight: 26
                                            horizontalPadding: 11
                                            cornerRadius: root.rBtnLg
                                            onClicked: {
                                                if (root.backend)
                                                    root.backend.layoutMode = 0;
                                            }
                                        }

                                        M3Button {
                                            text: root.ui.layoutExpanded || "Expanded"
                                            ghost: !(root.backend && root.backend.layoutMode === 1)
                                            activeChip: !!(root.backend && root.backend.layoutMode === 1)
                                            fontPixelSize: 12 + root.fontDelta
                                            darkMode: root.darkMode
                                            theme: root.theme
                                            buttonHeight: 26
                                            horizontalPadding: 11
                                            cornerRadius: root.rBtnLg
                                            onClicked: {
                                                if (root.backend)
                                                    root.backend.layoutMode = 1;
                                            }
                                        }
                                    }
                                }
                            }

                            Item {
                                readonly property bool activeMode: !!(root.backend && root.backend.layoutMode === 0)

                                width: parent.width
                                height: activeMode ? 47 : 0
                                opacity: activeMode ? 1 : 0
                                visible: height > 0.5
                                clip: true

                                Behavior on height {
                                    NumberAnimation {
                                        duration: 120
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: 95
                                    }
                                }

                                RowDivider {
                                    anchors.top: parent.top
                                }

                                Item {
                                    anchors.fill: parent
                                    anchors.topMargin: 1

                                    Text {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 14
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.right: minimalStyleBox.left
                                        anchors.rightMargin: 10
                                        elide: Text.ElideRight
                                        text: root.ui.secMinimalStyle ? (root.ui.secMinimalStyle.charAt(0).toUpperCase() + root.ui.secMinimalStyle.slice(1).toLowerCase()) : "Minimal interface"
                                        color: root.fgLabel
                                        font.pixelSize: 13 + root.fontDelta
                                    }

                                    Rectangle {
                                        id: minimalStyleBox

                                        anchors.right: parent.right
                                        anchors.rightMargin: 10
                                        anchors.verticalCenter: parent.verticalCenter
                                        height: 30
                                        width: minimalStyleRow.implicitWidth + 4
                                        radius: root.rBox
                                        color: root.bgInput
                                        border.width: 1
                                        border.color: root.borderGroup

                                        Row {
                                            id: minimalStyleRow

                                            anchors.centerIn: parent
                                            spacing: 2

                                            M3Button {
                                                text: root.ui.minimalNormal || "Normal"
                                                ghost: !(root.backend && !root.backend.minimalCompact)
                                                activeChip: !!(root.backend && !root.backend.minimalCompact)
                                                fontPixelSize: 12 + root.fontDelta
                                                darkMode: root.darkMode
                                                theme: root.theme
                                                buttonHeight: 26
                                                horizontalPadding: 11
                                                cornerRadius: root.rBtnLg
                                                onClicked: {
                                                    if (root.backend)
                                                        root.backend.minimalCompact = false;
                                                }
                                            }

                                            M3Button {
                                                text: root.ui.minimalCompact || "Compact"
                                                ghost: !(root.backend && root.backend.minimalCompact)
                                                activeChip: !!(root.backend && root.backend.minimalCompact)
                                                fontPixelSize: 12 + root.fontDelta
                                                darkMode: root.darkMode
                                                theme: root.theme
                                                buttonHeight: 26
                                                horizontalPadding: 11
                                                cornerRadius: root.rBtnLg
                                                onClicked: {
                                                    if (root.backend)
                                                        root.backend.minimalCompact = true;
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            Item {
                                readonly property bool activeMode: !!(root.backend && root.backend.layoutMode === 1)

                                width: parent.width
                                height: activeMode ? 94 : 0
                                opacity: activeMode ? 1 : 0
                                visible: height > 0.5
                                clip: true

                                Behavior on height {
                                    NumberAnimation {
                                        duration: 130
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: 100
                                    }
                                }

                                Column {
                                    width: parent.width
                                    spacing: 0

                                    RowDivider {}

                                    Item {
                                        width: parent.width
                                        height: 46

                                        Text {
                                            anchors.left: parent.left
                                            anchors.leftMargin: 14
                                            anchors.verticalCenter: parent.verticalCenter
                                            anchors.right: iconSizeBox.left
                                            anchors.rightMargin: 10
                                            elide: Text.ElideRight
                                            text: root.ui.lblIconSize || "Icon size"
                                            color: root.fgLabel
                                            font.pixelSize: 13 + root.fontDelta
                                        }

                                        Rectangle {
                                            id: iconSizeBox

                                            anchors.right: parent.right
                                            anchors.rightMargin: 10
                                            anchors.verticalCenter: parent.verticalCenter
                                            height: 30
                                            width: iconSizeRow.implicitWidth + 4
                                            radius: root.rBox
                                            color: root.bgInput
                                            border.width: 1
                                            border.color: root.borderGroup

                                            Row {
                                                id: iconSizeRow

                                                anchors.centerIn: parent
                                                spacing: 2

                                                M3Button {
                                                    text: root.ui.iconSmall || "S"
                                                    ghost: !(root.backend && root.backend.expandedIconSize <= 16)
                                                    activeChip: !!(root.backend && root.backend.expandedIconSize <= 16)
                                                    fontPixelSize: 12 + root.fontDelta
                                                    darkMode: root.darkMode
                                                    theme: root.theme
                                                    buttonHeight: 26
                                                    horizontalPadding: 10
                                                    cornerRadius: root.rBtnLg
                                                    onClicked: {
                                                        if (root.backend)
                                                            root.backend.expandedIconSize = 15;
                                                    }
                                                }

                                                M3Button {
                                                    text: root.ui.iconMedium || "M"
                                                    ghost: !(root.backend && root.backend.expandedIconSize > 16 && root.backend.expandedIconSize <= 19)
                                                    activeChip: !!(root.backend && root.backend.expandedIconSize > 16 && root.backend.expandedIconSize <= 19)
                                                    fontPixelSize: 12 + root.fontDelta
                                                    darkMode: root.darkMode
                                                    theme: root.theme
                                                    buttonHeight: 26
                                                    horizontalPadding: 10
                                                    cornerRadius: root.rBtnLg
                                                    onClicked: {
                                                        if (root.backend)
                                                            root.backend.expandedIconSize = 18;
                                                    }
                                                }

                                                M3Button {
                                                    text: root.ui.iconLarge || "L"
                                                    ghost: !(root.backend && root.backend.expandedIconSize > 19 && root.backend.expandedIconSize <= 22)
                                                    activeChip: !!(root.backend && root.backend.expandedIconSize > 19 && root.backend.expandedIconSize <= 22)
                                                    fontPixelSize: 12 + root.fontDelta
                                                    darkMode: root.darkMode
                                                    theme: root.theme
                                                    buttonHeight: 26
                                                    horizontalPadding: 10
                                                    cornerRadius: root.rBtnLg
                                                    onClicked: {
                                                        if (root.backend)
                                                            root.backend.expandedIconSize = 21;
                                                    }
                                                }

                                                M3Button {
                                                    text: root.ui.iconXLarge || "XL"
                                                    ghost: !(root.backend && root.backend.expandedIconSize > 22)
                                                    activeChip: !!(root.backend && root.backend.expandedIconSize > 22)
                                                    fontPixelSize: 12 + root.fontDelta
                                                    darkMode: root.darkMode
                                                    theme: root.theme
                                                    buttonHeight: 26
                                                    horizontalPadding: 10
                                                    cornerRadius: root.rBtnLg
                                                    onClicked: {
                                                        if (root.backend)
                                                            root.backend.expandedIconSize = 25;
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    RowDivider {}

                                    Item {
                                        width: parent.width
                                        height: 46

                                        Text {
                                            anchors.left: parent.left
                                            anchors.leftMargin: 14
                                            anchors.verticalCenter: parent.verticalCenter
                                            anchors.right: sidebarScaleCtrl.left
                                            anchors.rightMargin: 10
                                            elide: Text.ElideRight
                                            text: root.ui.lblSidebarScale || "Sidebar scale"
                                            color: root.fgLabel
                                            font.pixelSize: 13 + root.fontDelta
                                        }

                                        StepperControl {
                                            id: sidebarScaleCtrl

                                            anchors.right: parent.right
                                            anchors.rightMargin: 10
                                            anchors.verticalCenter: parent.verticalCenter
                                            valueText: (root.backend ? root.backend.sidebarScalePercent : 100) + "%"
                                            resetTip: root.ui.resetSidebarScaleTip || "Reset sidebar scale"
                                            onDecrementClicked: {
                                                if (root.backend)
                                                    root.backend.sidebarScaleOut();
                                            }
                                            onResetClicked: {
                                                if (root.backend)
                                                    root.backend.sidebarScaleReset();
                                            }
                                            onIncrementClicked: {
                                                if (root.backend)
                                                    root.backend.sidebarScaleIn();
                                            }
                                        }
                                    }
                                }
                            }

                            RowDivider {}

                            Item {
                                width: parent.width
                                height: 46

                                Text {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.right: zoomCtrl.left
                                    anchors.rightMargin: 10
                                    elide: Text.ElideRight
                                    text: root.ui.lblZoom || "Zoom"
                                    color: root.fgLabel
                                    font.pixelSize: 13 + root.fontDelta
                                }

                                StepperControl {
                                    id: zoomCtrl

                                    anchors.right: parent.right
                                    anchors.rightMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    valueText: (root.backend ? root.backend.zoomPercent : 100) + "%"
                                    resetTip: root.ui.resetZoomTip || "Reset (Ctrl+0)"
                                    onDecrementClicked: {
                                        if (root.backend)
                                            root.backend.zoomOut();
                                    }
                                    onResetClicked: {
                                        if (root.backend)
                                            root.backend.zoomReset();
                                    }
                                    onIncrementClicked: {
                                        if (root.backend)
                                            root.backend.zoomIn();
                                    }
                                }
                            }
                        }
                    }

                    SectionLabel {
                        text: root.ui.secEditor || "EDITOR"
                    }

                    Rectangle {
                        width: parent.width
                        height: editorCol.implicitHeight
                        radius: root.rBox
                        color: root.bgGroup
                        border.width: 1
                        border.color: root.borderGroup

                        Column {
                            id: editorCol

                            width: parent.width
                            spacing: 0

                            Item {
                                width: parent.width
                                height: 46

                                Text {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.right: lineNumSwitch.left
                                    anchors.rightMargin: 10
                                    elide: Text.ElideRight
                                    text: root.ui.lblLineNumbers || "Line numbers"
                                    color: root.fgLabel
                                    font.pixelSize: 13 + root.fontDelta
                                }

                                M3Switch {
                                    id: lineNumSwitch

                                    radii: root.radii
                                    anchors.right: parent.right
                                    anchors.rightMargin: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    darkMode: root.darkMode
                                    theme: root.theme
                                    checked: root.backend ? root.backend.showLineNumbers : true
                                    onToggled: function (v) {
                                        if (root.backend)
                                            root.backend.showLineNumbers = v;
                                    }
                                }
                            }

                            RowDivider {}

                            Item {
                                width: parent.width
                                height: 46

                                Text {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.right: indentSwitch.left
                                    anchors.rightMargin: 10
                                    elide: Text.ElideRight
                                    text: root.ui.lblIndentGuides || "Indent guides"
                                    color: root.fgLabel
                                    font.pixelSize: 13 + root.fontDelta
                                }

                                M3Switch {
                                    id: indentSwitch

                                    radii: root.radii
                                    anchors.right: parent.right
                                    anchors.rightMargin: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    darkMode: root.darkMode
                                    theme: root.theme
                                    checked: root.backend ? root.backend.showIndentGuides : true
                                    onToggled: function (v) {
                                        if (root.backend)
                                            root.backend.showIndentGuides = v;
                                    }
                                }
                            }

                            RowDivider {}

                            Item {
                                width: parent.width
                                height: 46

                                Text {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.right: syntaxSwitch.left
                                    anchors.rightMargin: 10
                                    elide: Text.ElideRight
                                    text: root.ui.lblSyntax || "Syntax highlighting"
                                    color: root.fgLabel
                                    font.pixelSize: 13 + root.fontDelta
                                }

                                M3Switch {
                                    id: syntaxSwitch

                                    radii: root.radii
                                    anchors.right: parent.right
                                    anchors.rightMargin: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    darkMode: root.darkMode
                                    theme: root.theme
                                    checked: root.backend ? root.backend.syntaxEnabled : true
                                    onToggled: function (v) {
                                        if (root.backend)
                                            root.backend.syntaxEnabled = v;
                                    }
                                }
                            }

                            RowDivider {}

                            Item {
                                width: parent.width
                                height: 46

                                Text {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.right: wordWrapHint.left
                                    anchors.rightMargin: 10
                                    elide: Text.ElideRight
                                    text: root.ui.lblWordWrap || "Word wrap"
                                    color: root.fgLabel
                                    font.pixelSize: 13 + root.fontDelta
                                }

                                Text {
                                    id: wordWrapHint

                                    anchors.right: wordWrapSwitch.left
                                    anchors.rightMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Alt+W"
                                    color: root.fgSub
                                    font.pixelSize: 11 + root.fontDelta
                                }

                                M3Switch {
                                    id: wordWrapSwitch

                                    radii: root.radii
                                    anchors.right: parent.right
                                    anchors.rightMargin: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    darkMode: root.darkMode
                                    theme: root.theme
                                    checked: root.backend ? root.backend.wordWrap : false
                                    onToggled: function (v) {
                                        if (root.backend)
                                            root.backend.wordWrap = v;
                                    }
                                }
                            }

                            RowDivider {}

                            Item {
                                width: parent.width
                                height: 46

                                Text {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.right: sqlFormatHint.left
                                    anchors.rightMargin: 10
                                    elide: Text.ElideRight
                                    text: root.ui.lblSqlFormatOnSave || "Format SQL keywords on save"
                                    color: root.fgLabel
                                    font.pixelSize: 13 + root.fontDelta
                                }

                                Text {
                                    id: sqlFormatHint

                                    anchors.right: sqlFormatSwitch.left
                                    anchors.rightMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Alt+F"
                                    color: root.fgSub
                                    font.pixelSize: 11 + root.fontDelta
                                }

                                M3Switch {
                                    id: sqlFormatSwitch

                                    radii: root.radii
                                    anchors.right: parent.right
                                    anchors.rightMargin: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    darkMode: root.darkMode
                                    theme: root.theme
                                    checked: root.backend ? root.backend.sqlFormatOnSave : false
                                    onToggled: function (v) {
                                        if (root.backend)
                                            root.backend.sqlFormatOnSave = v;
                                    }
                                }
                            }

                            RowDivider {}

                            Item {
                                width: parent.width
                                height: 46

                                Text {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.right: sqlAutoUpperSwitch.left
                                    anchors.rightMargin: 10
                                    elide: Text.ElideRight
                                    text: root.ui.lblSqlAutoUppercase || "SQL: uppercase keywords while typing"
                                    color: root.fgLabel
                                    font.pixelSize: 13 + root.fontDelta
                                }

                                M3Switch {
                                    id: sqlAutoUpperSwitch

                                    radii: root.radii
                                    anchors.right: parent.right
                                    anchors.rightMargin: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    darkMode: root.darkMode
                                    theme: root.theme
                                    checked: root.backend ? root.backend.sqlAutoUppercase : false
                                    onToggled: function (v) {
                                        if (root.backend)
                                            root.backend.sqlAutoUppercase = v;
                                    }
                                }
                            }
                        }
                    }

                    SectionLabel {
                        text: root.ui.secFiles || "FILES"
                    }

                    Rectangle {
                        width: parent.width
                        height: systemFilesCol.implicitHeight
                        radius: root.rBox
                        color: root.bgGroup
                        border.width: 1
                        border.color: root.borderGroup

                        Column {
                            id: systemFilesCol

                            width: parent.width
                            spacing: 0

                            Item {
                                width: parent.width
                                height: 46

                                Text {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 14
                                    anchors.right: openModeBox.left
                                    anchors.rightMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    elide: Text.ElideRight
                                    text: root.ui.lblOpenFilesMode || "Open external files"
                                    color: root.fgLabel
                                    font.pixelSize: 13 + root.fontDelta
                                }

                                Rectangle {
                                    id: openModeBox

                                    anchors.right: parent.right
                                    anchors.rightMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    height: 30
                                    width: openModeRow.implicitWidth + 4
                                    radius: root.rBox
                                    color: root.bgInput
                                    border.width: 1
                                    border.color: root.borderGroup

                                    Row {
                                        id: openModeRow

                                        anchors.centerIn: parent
                                        spacing: 2

                                        M3Button {
                                            text: root.ui.openModeNewTab || "New tab"
                                            ghost: !(root.backend && root.backend.openFileMode === 0)
                                            activeChip: !!(root.backend && root.backend.openFileMode === 0)
                                            fontPixelSize: 12 + root.fontDelta
                                            darkMode: root.darkMode
                                            theme: root.theme
                                            buttonHeight: 26
                                            horizontalPadding: 11
                                            cornerRadius: root.rBtnLg
                                            onClicked: {
                                                if (root.backend)
                                                    root.backend.openFileMode = 0;
                                            }
                                        }

                                        M3Button {
                                            text: root.ui.openModeNewWindow || "New window"
                                            ghost: !(root.backend && root.backend.openFileMode === 1)
                                            activeChip: !!(root.backend && root.backend.openFileMode === 1)
                                            fontPixelSize: 12 + root.fontDelta
                                            darkMode: root.darkMode
                                            theme: root.theme
                                            buttonHeight: 26
                                            horizontalPadding: 11
                                            cornerRadius: root.rBtnLg
                                            onClicked: {
                                                if (root.backend)
                                                    root.backend.openFileMode = 1;
                                            }
                                        }
                                    }
                                }
                            }

                            RowDivider {}

                            Item {
                                width: parent.width
                                height: 46

                                Text {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 14
                                    anchors.right: deleteModeBox.left
                                    anchors.rightMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    elide: Text.ElideRight
                                    text: root.ui.lblDeleteMode || "Delete files"
                                    color: root.fgLabel
                                    font.pixelSize: 13 + root.fontDelta
                                }

                                Rectangle {
                                    id: deleteModeBox

                                    anchors.right: parent.right
                                    anchors.rightMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    height: 30
                                    width: deleteModeRow.implicitWidth + 4
                                    radius: root.rBox
                                    color: root.bgInput
                                    border.width: 1
                                    border.color: root.borderGroup

                                    Row {
                                        id: deleteModeRow

                                        anchors.centerIn: parent
                                        spacing: 2

                                        M3Button {
                                            text: root.ui.deleteTrash || "Trash"
                                            ghost: !(root.backend && root.backend.deleteMode === 0)
                                            activeChip: !!(root.backend && root.backend.deleteMode === 0)
                                            fontPixelSize: 12 + root.fontDelta
                                            darkMode: root.darkMode
                                            theme: root.theme
                                            buttonHeight: 26
                                            horizontalPadding: 11
                                            cornerRadius: root.rBtnLg
                                            onClicked: {
                                                if (root.backend)
                                                    root.backend.deleteMode = 0;
                                            }
                                        }

                                        M3Button {
                                            text: root.ui.deletePermanent || "Permanently"
                                            ghost: !(root.backend && root.backend.deleteMode === 1)
                                            activeChip: !!(root.backend && root.backend.deleteMode === 1)
                                            fontPixelSize: 12 + root.fontDelta
                                            darkMode: root.darkMode
                                            theme: root.theme
                                            buttonHeight: 26
                                            horizontalPadding: 11
                                            cornerRadius: root.rBtnLg
                                            onClicked: {
                                                if (root.backend)
                                                    root.backend.deleteMode = 1;
                                            }
                                        }
                                    }
                                }
                            }

                            RowDivider {}

                            Item {
                                width: parent.width
                                height: 46

                                Text {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 14
                                    anchors.right: confirmDelSwitch.left
                                    anchors.rightMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    elide: Text.ElideRight
                                    text: root.ui.lblConfirmDelete || "Confirm before deleting"
                                    color: root.fgLabel
                                    font.pixelSize: 13 + root.fontDelta
                                }

                                M3Switch {
                                    id: confirmDelSwitch

                                    radii: root.radii
                                    anchors.right: parent.right
                                    anchors.rightMargin: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    darkMode: root.darkMode
                                    theme: root.theme
                                    checked: root.backend ? root.backend.confirmDelete : true
                                    onToggled: function (v) {
                                        if (root.backend)
                                            root.backend.confirmDelete = v;
                                    }
                                }
                            }
                        }
                    }
                }

                Column {
                    visible: root.activeSettingsTab === 1
                    width: parent.width
                    spacing: 12

                    SectionLabel {
                        text: (root.ui.lblTheme || "THEME").toUpperCase()
                    }

                    Grid {
                        id: themeGrid

                        width: parent.width
                        columns: 2
                        columnSpacing: 10
                        rowSpacing: 10

                        Repeater {
                            model: [
                                {
                                    "mode": 2,
                                    "title": root.ui.themeDark || "Dark",
                                    "cShell": "#0d0e11",
                                    "cGutter": "#121318",
                                    "cEditor": "#16181e",
                                    "cLine": "#1f232c",
                                    "cFg": "#f0f2f6",
                                    "cMuted": "#697082",
                                    "cAccent": "#7aa2f7",
                                    "cBorder": "#2a2f3c"
                                },
                                {
                                    "mode": 1,
                                    "title": root.ui.themeLight || "Light",
                                    "cShell": "#ebedf2",
                                    "cGutter": "#f5f6f9",
                                    "cEditor": "#ffffff",
                                    "cLine": "#eff2f8",
                                    "cFg": "#14161a",
                                    "cMuted": "#9aa2b2",
                                    "cAccent": "#2563eb",
                                    "cBorder": "#cfd5e2"
                                },
                                {
                                    "mode": 3,
                                    "title": root.ui.themeGraphite || "Graphite",
                                    "cShell": "#101012",
                                    "cGutter": "#151518",
                                    "cEditor": "#18181b",
                                    "cLine": "#212126",
                                    "cFg": "#f2f2f5",
                                    "cMuted": "#6b6b76",
                                    "cAccent": "#d4d4dc",
                                    "cBorder": "#2f2f37"
                                },
                                {
                                    "mode": 4,
                                    "title": root.ui.themeCarbonNo8 || "Carbon №8",
                                    "cShell": "#0d1012",
                                    "cGutter": "#111518",
                                    "cEditor": "#14191c",
                                    "cLine": "#162d28",
                                    "cFg": "#edf4f2",
                                    "cMuted": "#5a6b73",
                                    "cAccent": "#00e5a3",
                                    "cBorder": "#243538"
                                }
                            ]

                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool isCurrent: root.backend && root.backend.themeMode === modelData.mode

                                width: Math.floor((themeGrid.width - themeGrid.columnSpacing) / 2)
                                height: 96 + root.fontDelta * 4
                                radius: root.rThemeCard
                                color: isCurrent ? root.chipBgCol : (themeCardMa.containsMouse ? root.bgHover : root.bgGroup)
                                border.width: isCurrent ? 1.5 : 1
                                border.color: isCurrent ? root.accentCol : (themeCardMa.containsMouse ? root.borderHover : root.borderGroup)
                                clip: true

                                Behavior on color {
                                    ColorAnimation {
                                        duration: 90
                                    }
                                }

                                Behavior on border.color {
                                    ColorAnimation {
                                        duration: 90
                                    }
                                }

                                Rectangle {
                                    id: miniPreview

                                    anchors.top: parent.top
                                    anchors.topMargin: 8
                                    anchors.left: parent.left
                                    anchors.leftMargin: 8
                                    anchors.right: parent.right
                                    anchors.rightMargin: 8
                                    height: 56 + root.fontDelta * 2
                                    radius: root.rThemeMini
                                    color: parent.modelData.cShell
                                    border.width: 1
                                    border.color: parent.modelData.cBorder
                                    clip: true

                                    Item {
                                        id: miniTop

                                        anchors.top: parent.top
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        height: 12

                                        Row {
                                            anchors.left: parent.left
                                            anchors.leftMargin: 7
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 4

                                            Rectangle {
                                                width: 4
                                                height: 4
                                                radius: 2
                                                color: miniPreview.parent.modelData.cAccent
                                            }

                                            Rectangle {
                                                width: 4
                                                height: 4
                                                radius: 2
                                                color: miniPreview.parent.modelData.cMuted
                                                opacity: 0.65
                                            }

                                            Rectangle {
                                                width: 4
                                                height: 4
                                                radius: 2
                                                color: miniPreview.parent.modelData.cMuted
                                                opacity: 0.45
                                            }
                                        }
                                    }

                                    Rectangle {
                                        id: miniTopDiv

                                        anchors.top: miniTop.bottom
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        height: 1
                                        color: miniPreview.parent.modelData.cBorder
                                    }

                                    Row {
                                        anchors.top: miniTopDiv.bottom
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.bottom: parent.bottom
                                        spacing: 0

                                        Rectangle {
                                            width: 16
                                            height: parent.height
                                            color: miniPreview.parent.modelData.cGutter

                                            Column {
                                                anchors.centerIn: parent
                                                spacing: 4

                                                Rectangle {
                                                    width: 6
                                                    height: 2
                                                    radius: 1
                                                    color: miniPreview.parent.modelData.cMuted
                                                    opacity: 0.55
                                                }

                                                Rectangle {
                                                    width: 6
                                                    height: 2
                                                    radius: 1
                                                    color: miniPreview.parent.modelData.cAccent
                                                }

                                                Rectangle {
                                                    width: 6
                                                    height: 2
                                                    radius: 1
                                                    color: miniPreview.parent.modelData.cMuted
                                                    opacity: 0.55
                                                }
                                            }
                                        }

                                        Rectangle {
                                            width: 1
                                            height: parent.height
                                            color: miniPreview.parent.modelData.cBorder
                                        }

                                        Rectangle {
                                            width: parent.width - 17
                                            height: parent.height
                                            color: miniPreview.parent.modelData.cEditor

                                            Column {
                                                anchors.fill: parent
                                                anchors.margins: 6
                                                spacing: 3

                                                Row {
                                                    width: parent.width
                                                    height: 5
                                                    spacing: 4

                                                    Rectangle {
                                                        width: parent.width * 0.28
                                                        height: 3
                                                        radius: 1.5
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        color: miniPreview.parent.modelData.cAccent
                                                    }

                                                    Rectangle {
                                                        width: parent.width * 0.36
                                                        height: 3
                                                        radius: 1.5
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        color: miniPreview.parent.modelData.cMuted
                                                        opacity: 0.75
                                                    }
                                                }

                                                Rectangle {
                                                    width: parent.width
                                                    height: 8
                                                    radius: 2
                                                    color: miniPreview.parent.modelData.cLine

                                                    Row {
                                                        anchors.left: parent.left
                                                        anchors.leftMargin: 3
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        spacing: 4

                                                        Rectangle {
                                                            width: miniPreview.width * 0.34
                                                            height: 3
                                                            radius: 1.5
                                                            color: miniPreview.parent.modelData.cFg
                                                        }

                                                        Rectangle {
                                                            width: miniPreview.width * 0.2
                                                            height: 3
                                                            radius: 1.5
                                                            color: miniPreview.parent.modelData.cAccent
                                                        }
                                                    }
                                                }

                                                Row {
                                                    width: parent.width
                                                    height: 5
                                                    spacing: 4

                                                    Rectangle {
                                                        width: parent.width * 0.18
                                                        height: 3
                                                        radius: 1.5
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        color: miniPreview.parent.modelData.cMuted
                                                        opacity: 0.65
                                                    }

                                                    Rectangle {
                                                        width: parent.width * 0.46
                                                        height: 3
                                                        radius: 1.5
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        color: miniPreview.parent.modelData.cFg
                                                        opacity: 0.55
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                Item {
                                    anchors.top: miniPreview.bottom
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10

                                    Text {
                                        anchors.left: parent.left
                                        anchors.right: cardCheck.left
                                        anchors.rightMargin: 8
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: parent.parent.modelData.title
                                        color: parent.parent.isCurrent ? root.fgTitle : root.fgLabel
                                        font.pixelSize: 12 + root.fontDelta
                                        font.weight: parent.parent.isCurrent ? Font.DemiBold : Font.Medium
                                        elide: Text.ElideRight
                                    }

                                    Rectangle {
                                        id: cardCheck

                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 16
                                        height: 16
                                        radius: 8
                                        color: parent.parent.isCurrent ? root.accentCol : "transparent"
                                        border.width: parent.parent.isCurrent ? 0 : 1.5
                                        border.color: root.borderGroup

                                        Image {
                                            visible: parent.parent.parent.isCurrent
                                            anchors.centerIn: parent
                                            width: 10
                                            height: 10
                                            sourceSize: Qt.size(20, 20)
                                            smooth: true
                                            source: visible ? root.checkIconUri(root.theme.fgOnPrimary || (root.darkMode ? "#111215" : "#ffffff")) : ""
                                        }
                                    }
                                }

                                MouseArea {
                                    id: themeCardMa

                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (root.backend)
                                            root.backend.themeMode = parent.modelData.mode;
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        readonly property bool isCurrent: root.backend && root.backend.themeMode === 0

                        width: parent.width
                        height: 62 + root.fontDelta * 3
                        radius: root.rThemeCard
                        color: isCurrent ? root.chipBgCol : (sysThemeMa.containsMouse ? root.bgHover : root.bgGroup)
                        border.width: isCurrent ? 1.5 : 1
                        border.color: isCurrent ? root.accentCol : (sysThemeMa.containsMouse ? root.borderHover : root.borderGroup)
                        clip: true

                        Behavior on color {
                            ColorAnimation {
                                duration: 90
                            }
                        }

                        Behavior on border.color {
                            ColorAnimation {
                                duration: 90
                            }
                        }

                        Rectangle {
                            id: sysPreview

                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            width: 136 + root.fontDelta * 8
                            height: parent.height - 16
                            radius: root.rThemeMini
                            border.width: 1
                            border.color: root.borderGroup
                            clip: true

                            Row {
                                anchors.fill: parent
                                spacing: 0

                                Rectangle {
                                    width: Math.floor(parent.width / 2)
                                    height: parent.height
                                    color: "#16181e"

                                    Rectangle {
                                        anchors.top: parent.top
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        height: 10
                                        color: "#0d0e11"
                                    }

                                    Column {
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.top: parent.top
                                        anchors.topMargin: 15
                                        anchors.leftMargin: 7
                                        anchors.rightMargin: 6
                                        spacing: 4

                                        Rectangle {
                                            width: parent.width * 0.72
                                            height: 3
                                            radius: 1.5
                                            color: "#7aa2f7"
                                        }

                                        Rectangle {
                                            width: parent.width * 0.9
                                            height: 3
                                            radius: 1.5
                                            color: "#f0f2f6"
                                            opacity: 0.75
                                        }

                                        Rectangle {
                                            width: parent.width * 0.55
                                            height: 3
                                            radius: 1.5
                                            color: "#697082"
                                        }
                                    }
                                }

                                Rectangle {
                                    width: 1
                                    height: parent.height
                                    color: root.borderGroup
                                }

                                Rectangle {
                                    width: parent.width - Math.floor(parent.width / 2) - 1
                                    height: parent.height
                                    color: "#ffffff"

                                    Rectangle {
                                        anchors.top: parent.top
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        height: 10
                                        color: "#ebedf2"
                                    }

                                    Column {
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.top: parent.top
                                        anchors.topMargin: 15
                                        anchors.leftMargin: 7
                                        anchors.rightMargin: 6
                                        spacing: 4

                                        Rectangle {
                                            width: parent.width * 0.72
                                            height: 3
                                            radius: 1.5
                                            color: "#2563eb"
                                        }

                                        Rectangle {
                                            width: parent.width * 0.9
                                            height: 3
                                            radius: 1.5
                                            color: "#14161a"
                                            opacity: 0.75
                                        }

                                        Rectangle {
                                            width: parent.width * 0.55
                                            height: 3
                                            radius: 1.5
                                            color: "#9aa2b2"
                                        }
                                    }
                                }
                            }
                        }

                        Column {
                            anchors.left: sysPreview.right
                            anchors.leftMargin: 14
                            anchors.right: sysCheck.left
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2

                            Text {
                                text: root.ui.themeSystem || "System"
                                color: parent.parent.isCurrent ? root.fgTitle : root.fgLabel
                                font.pixelSize: 13 + root.fontDelta
                                font.weight: parent.parent.isCurrent ? Font.DemiBold : Font.Medium
                            }

                            Text {
                                width: parent.width
                                text: root.ui.themeSystemDesc || "Follows OS & desktop palette"
                                color: root.fgSub
                                font.pixelSize: 11 + root.fontDelta
                                elide: Text.ElideRight
                            }
                        }

                        Rectangle {
                            id: sysCheck

                            anchors.right: parent.right
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            width: 16
                            height: 16
                            radius: 8
                            color: parent.isCurrent ? root.accentCol : "transparent"
                            border.width: parent.isCurrent ? 0 : 1.5
                            border.color: root.borderGroup

                            Image {
                                visible: parent.parent.isCurrent
                                anchors.centerIn: parent
                                width: 10
                                height: 10
                                sourceSize: Qt.size(20, 20)
                                smooth: true
                                source: visible ? root.checkIconUri(root.theme.fgOnPrimary || (root.darkMode ? "#111215" : "#ffffff")) : ""
                            }
                        }

                        MouseArea {
                            id: sysThemeMa

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.backend)
                                    root.backend.themeMode = 0;
                            }
                        }
                    }

                    SectionLabel {
                        text: (root.ui.secCorners || "CORNER RADIUS").toUpperCase()
                    }

                    Rectangle {
                        width: parent.width
                        height: 44
                        radius: root.rBox
                        color: root.bgGroup
                        border.width: 1
                        border.color: root.borderGroup

                        Row {
                            id: cornerSegRow

                            anchors.fill: parent
                            anchors.margins: 4
                            spacing: 4

                            Repeater {
                                model: [
                                    {
                                        "mode": 0,
                                        "label": root.ui.cornerOriginal || "Original"
                                    },
                                    {
                                        "mode": 1,
                                        "label": root.ui.cornerSoft || "Soft"
                                    },
                                    {
                                        "mode": 2,
                                        "label": root.ui.cornerCrisp || "Crisp"
                                    },
                                    {
                                        "mode": 3,
                                        "label": root.ui.cornerSharp || "Sharp"
                                    }
                                ]

                                delegate: M3Button {
                                    required property var modelData
                                    readonly property bool isCurrent: root.backend && root.backend.cornerRadiusMode === modelData.mode

                                    buttonWidth: Math.floor((cornerSegRow.width - cornerSegRow.spacing * 3) / 4)
                                    buttonHeight: cornerSegRow.height
                                    text: modelData.label
                                    ghost: !isCurrent
                                    activeChip: isCurrent
                                    fontPixelSize: 12 + root.fontDelta
                                    darkMode: root.darkMode
                                    theme: root.theme
                                    radii: root.radii
                                    cornerRadius: root.rBtnMd
                                    onClicked: {
                                        if (root.backend)
                                            root.backend.cornerRadiusMode = modelData.mode;
                                    }
                                }
                            }
                        }
                    }

                    SectionLabel {
                        text: (root.ui.secFont || "FONT").toUpperCase()
                    }

                    Rectangle {
                        width: parent.width
                        height: fontCol.implicitHeight
                        radius: root.rBox
                        color: root.bgGroup
                        border.width: 1
                        border.color: root.borderGroup

                        Column {
                            id: fontCol

                            width: parent.width
                            spacing: 0

                            Item {
                                width: parent.width
                                height: 46

                                Text {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.right: singleFontSwitch.left
                                    anchors.rightMargin: 10
                                    elide: Text.ElideRight
                                    text: root.ui.lblSingleFont || "Same font for everything"
                                    color: root.fgLabel
                                    font.pixelSize: 13 + root.fontDelta
                                }

                                M3Switch {
                                    id: singleFontSwitch

                                    radii: root.radii
                                    anchors.right: parent.right
                                    anchors.rightMargin: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    darkMode: root.darkMode
                                    theme: root.theme
                                    checked: root.backend ? root.backend.singleFont : true
                                    onToggled: function (v) {
                                        if (v)
                                            uiFontDd.closePopup();
                                        if (root.backend)
                                            root.backend.singleFont = v;
                                    }
                                }
                            }

                            RowDivider {}

                            Item {
                                width: parent.width
                                height: 46

                                Text {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.right: fontDd.left
                                    anchors.rightMargin: 10
                                    elide: Text.ElideRight
                                    text: (root.backend && !root.backend.singleFont) ? (root.ui.lblEditorFont || "Editor font") : (root.ui.lblUnifiedFont || "Font")
                                    color: root.fgLabel
                                    font.pixelSize: 13 + root.fontDelta
                                }

                                SettingDropdown {
                                    id: fontDd

                                    anchors.right: parent.right
                                    anchors.rightMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 216 + root.fontDelta * 12
                                    popupWidth: 236 + root.fontDelta * 12
                                    itemsModel: root.backend ? root.backend.monoFontsModel : []
                                    currentValue: root.backend ? root.backend.monoFontFamily : ""
                                    displayText: currentValue
                                    fontPreview: true
                                    onItemSelected: function (itemData) {
                                        if (root.backend)
                                            root.backend.monoFontFamily = itemData;
                                    }
                                }
                            }

                            Item {
                                readonly property bool activeRow: !!(root.backend && !root.backend.singleFont)

                                width: parent.width
                                height: activeRow ? 47 : 0
                                opacity: activeRow ? 1 : 0
                                visible: height > 0.5
                                clip: true

                                Behavior on height {
                                    NumberAnimation {
                                        duration: 120
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: 95
                                    }
                                }

                                RowDivider {
                                    anchors.top: parent.top
                                }

                                Item {
                                    anchors.fill: parent
                                    anchors.topMargin: 1

                                    Text {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 14
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.right: uiFontDd.left
                                        anchors.rightMargin: 10
                                        elide: Text.ElideRight
                                        text: root.ui.lblUiFont || "App font"
                                        color: root.fgLabel
                                        font.pixelSize: 13 + root.fontDelta
                                    }

                                    SettingDropdown {
                                        id: uiFontDd

                                        anchors.right: parent.right
                                        anchors.rightMargin: 10
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 216 + root.fontDelta * 12
                                        popupWidth: 236 + root.fontDelta * 12
                                        itemsModel: root.backend ? root.backend.uiFontsModel : []
                                        currentValue: root.backend ? root.backend.uiFontFamily : ""
                                        displayText: currentValue
                                        fontPreview: true
                                        onItemSelected: function (itemData) {
                                            if (root.backend)
                                                root.backend.uiFontFamily = itemData;
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Column {
                    id: updatesTabCol

                    visible: root.activeSettingsTab === 2
                    width: parent.width
                    spacing: 0

                    Column {
                        id: updatesTopCol

                        width: parent.width
                        spacing: 12

                        SectionLabel {
                            text: root.ui.secUpdates || "UPDATES"
                        }

                        Rectangle {
                            width: parent.width
                            height: updatesCol.implicitHeight
                            radius: root.rBox
                            color: root.bgGroup
                            border.width: 1
                            border.color: root.borderGroup
                            clip: true

                            Column {
                                id: updatesCol

                                width: parent.width
                                spacing: 0

                                Item {
                                    width: parent.width
                                    height: Math.max(58, updStatusCol.implicitHeight + 22)

                                    Column {
                                        id: updStatusCol

                                        anchors.left: parent.left
                                        anchors.leftMargin: 14
                                        anchors.right: updBtnRow.left
                                        anchors.rightMargin: 10
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 2

                                        Text {
                                            width: parent.width
                                            elide: Text.ElideRight
                                            color: root.fgLabel
                                            font.pixelSize: 13 + root.fontDelta
                                            font.weight: Font.Medium
                                            text: {
                                                if (!root.updater)
                                                    return "";
                                                if (root.updStatus === 1)
                                                    return root.ui.updStatusChecking || "Checking for updates...";
                                                if (root.updStatus === 2)
                                                    return root.ui.updStatusUpToDate || "You're up to date";
                                                if (root.updStatus === 3)
                                                    return (root.ui.updStatusAvailable || "Update available") + " · v" + root.updater.availableVersion;
                                                if (root.updStatus === 4)
                                                    return (root.ui.updStatusDownloading || "Downloading update...") + " " + root.updater.downloadProgress + "%";
                                                if (root.updStatus === 5)
                                                    return (root.ui.updStatusReady || "Ready to install") + " · v" + root.updater.availableVersion;
                                                if (root.updStatus === 6)
                                                    return root.ui.updStatusInstalling || "Installing update...";
                                                if (root.updStatus === 7)
                                                    return root.ui.updStatusError || "Update check failed";
                                                return (root.ui.updStatusIdle || "Current version") + " v" + root.updater.currentVersion;
                                            }
                                        }

                                        Text {
                                            width: parent.width
                                            elide: Text.ElideRight
                                            color: root.fgSub
                                            font.pixelSize: 11 + root.fontDelta
                                            text: {
                                                if (!root.updater)
                                                    return "";
                                                if (root.updStatus === 7 && root.updater.errorMessage !== "")
                                                    return root.updater.errorMessage;
                                                if ((root.updStatus === 3 || root.updStatus === 5) && (root.updater.systemInstalled || !root.updater.canSelfUpdate))
                                                    return root.ui.updSystemHint || "System package detected — update via package manager or GitHub release.";
                                                const checked = root.formattedLastCheck();
                                                if (checked !== "")
                                                    return (root.ui.updLastChecked || "Last checked:") + " " + checked;
                                                return (root.ui.updCurrentPrefix || "Installed:") + " v" + root.updater.currentVersion;
                                            }
                                        }
                                    }

                                    Row {
                                        id: updBtnRow

                                        anchors.right: parent.right
                                        anchors.rightMargin: 10
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 6

                                        M3Button {
                                            visible: root.updStatus === 3 || root.updStatus === 5
                                            iconKind: "refresh"
                                            iconOnly: true
                                            ghost: true
                                            darkMode: root.darkMode
                                            theme: root.theme
                                            buttonHeight: 28
                                            radii: root.radii
                                            cornerRadius: root.rBtnMd
                                            tooltipText: root.ui.updBtnCheck || "Check for updates"
                                            onClicked: {
                                                if (root.updater)
                                                    root.updater.checkForUpdates(true);
                                            }
                                        }

                                        M3Button {
                                            visible: root.updStatus !== 3 && root.updStatus !== 4 && root.updStatus !== 5 && root.updStatus !== 6
                                            iconKind: "refresh"
                                            text: root.updStatus === 1 ? (root.ui.updStatusChecking || "Checking...") : (root.ui.updBtnCheck || "Check for updates")
                                            elevated: root.updStatus !== 1
                                            ghost: root.updStatus === 1
                                            fontPixelSize: 12 + root.fontDelta
                                            darkMode: root.darkMode
                                            theme: root.theme
                                            buttonHeight: 28
                                            horizontalPadding: 11
                                            radii: root.radii
                                            cornerRadius: root.rBtnMd
                                            onClicked: {
                                                if (root.updater && root.updStatus !== 1)
                                                    root.updater.checkForUpdates(true);
                                            }
                                        }

                                        M3Button {
                                            visible: root.updStatus === 3
                                            text: (root.updater && root.updater.canSelfUpdate) ? (root.ui.updBtnUpdate || "Update") : (root.ui.updBtnRelease || "Release")
                                            primaryFill: true
                                            fontPixelSize: 12 + root.fontDelta
                                            darkMode: root.darkMode
                                            theme: root.theme
                                            buttonHeight: 28
                                            horizontalPadding: 12
                                            radii: root.radii
                                            cornerRadius: root.rBtnMd
                                            onClicked: {
                                                if (root.updater)
                                                    root.updater.startDownload();
                                            }
                                        }

                                        M3Button {
                                            visible: root.updStatus === 5
                                            text: root.ui.updBtnRestart || "Restart & Update"
                                            primaryFill: true
                                            fontPixelSize: 12 + root.fontDelta
                                            darkMode: root.darkMode
                                            theme: root.theme
                                            buttonHeight: 28
                                            horizontalPadding: 12
                                            radii: root.radii
                                            cornerRadius: root.rBtnMd
                                            onClicked: root.updateRestartRequested()
                                        }
                                    }
                                }

                                Item {
                                    width: parent.width
                                    height: root.updStatus === 4 ? 22 : 0
                                    visible: height > 0.5
                                    clip: true

                                    Behavior on height {
                                        NumberAnimation {
                                            duration: 120
                                            easing.type: Easing.OutCubic
                                        }
                                    }

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.leftMargin: 14
                                        anchors.rightMargin: 14
                                        anchors.verticalCenter: parent.verticalCenter
                                        height: 5
                                        radius: 2.5
                                        color: root.borderDivider
                                        clip: true

                                        Rectangle {
                                            height: parent.height
                                            radius: 2.5
                                            color: root.fgTitle
                                            width: Math.max(6, parent.width * (root.updater ? Math.max(0, Math.min(100, root.updater.downloadProgress)) / 100 : 0))

                                            Behavior on width {
                                                NumberAnimation {
                                                    duration: 120
                                                    easing.type: Easing.OutCubic
                                                }
                                            }
                                        }
                                    }
                                }

                                RowDivider {}

                                Item {
                                    width: parent.width
                                    height: 46

                                    Text {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 14
                                        anchors.right: autoUpdSwitch.left
                                        anchors.rightMargin: 10
                                        anchors.verticalCenter: parent.verticalCenter
                                        elide: Text.ElideRight
                                        text: root.ui.lblAutoUpdate || "Check automatically"
                                        color: root.fgLabel
                                        font.pixelSize: 13 + root.fontDelta
                                    }

                                    M3Switch {
                                        id: autoUpdSwitch

                                        radii: root.radii
                                        anchors.right: parent.right
                                        anchors.rightMargin: 12
                                        anchors.verticalCenter: parent.verticalCenter
                                        darkMode: root.darkMode
                                        theme: root.theme
                                        checked: root.updater ? root.updater.autoCheck : true
                                        onToggled: function (v) {
                                            if (root.updater)
                                                root.updater.autoCheck = v;
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Item {
                        width: parent.width
                        height: Math.max(18, cardFlick.height - updatesTopCol.implicitHeight - updatesAboutCol.implicitHeight - 10)
                    }

                    Column {
                        id: updatesAboutCol

                        width: parent.width
                        spacing: 12

                        SectionLabel {
                            text: root.ui.secAbout || "ABOUT"
                        }

                        Rectangle {
                            width: parent.width
                            height: 60
                            radius: root.rBox
                            color: root.bgGroup
                            border.width: 1
                            border.color: root.borderGroup
                            clip: true

                            NullaMark {
                                id: aboutMark

                                size: 22
                                color: root.fgTitle
                                anchors.left: parent.left
                                anchors.leftMargin: 14
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Column {
                                anchors.left: aboutMark.right
                                anchors.leftMargin: 12
                                anchors.right: repoBtn.left
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 2

                                Text {
                                    width: parent.width
                                    elide: Text.ElideRight
                                    text: "Nulla" + (root.updater ? (" v" + root.updater.currentVersion) : "")
                                    color: root.fgTitle
                                    font.pixelSize: 13 + root.fontDelta
                                    font.weight: Font.DemiBold
                                }

                                Text {
                                    width: parent.width
                                    elide: Text.ElideRight
                                    text: (root.ui.updCreatedBy || "Created by") + " " + (root.updater ? root.updater.authorName : "pzwt4cc")
                                    color: root.fgSub
                                    font.pixelSize: 12 + root.fontDelta
                                }
                            }

                            M3Button {
                                id: repoBtn

                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                text: "GitHub"
                                elevated: true
                                fontPixelSize: 12 + root.fontDelta
                                darkMode: root.darkMode
                                theme: root.theme
                                buttonHeight: 28
                                horizontalPadding: 12
                                radii: root.radii
                                cornerRadius: root.rBtnMd
                                tooltipText: root.updater ? root.updater.repoUrl : "https://github.com/pzwt4cc/nulla"
                                onClicked: {
                                    if (root.updater)
                                        root.updater.openRepoPage();
                                }
                            }
                        }
                    }
                }
            }

            ScrollBar.vertical: ScrollBar {
                policy: ScrollBar.AsNeeded
                width: 6
                rightPadding: 2

                contentItem: Rectangle {
                    implicitWidth: 3
                    radius: 2
                    color: root.theme.scrollIdle || (root.darkMode ? "#3a3f4c" : "#c1c6d0")
                }
            }
        }
    }
}
