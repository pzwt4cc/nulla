import QtQuick
import QtQuick.Controls

Rectangle {
    id: root

    property bool open: true
    property int preferredWidth: 180
    property int maxWidth: 480
    property int scalePercent: 100
    property bool resizing: false
    property bool darkMode: true
    property var theme: ({})
    property var radii: ({})
    property var tabModel: null
    property int activeIndex: 0
    property string activeFilePath: ""
    property string workspaceRoot: ""
    property string workspaceName: ""
    property var folderEntries: []
    property var ui: ({})
    // Stable action IDs allow future settings to hide/filter menu entries without refactoring callers.
    property var disabledContextActions: []

    property color bgDrawer: "#131316"
    property color bgHover: "#27272d"
    property color bgSurfaceElev: "#202025"
    property color borderSubtle: "#242429"
    property color borderControl: "#34343c"
    property color borderFocus: "#727280"
    property color fgMain: "#f2f2f5"
    property color fgMuted: "#9d9da9"
    property color fgSub: "#787885"

    signal tabActivated(int index)
    signal tabClosed(int index)
    signal resizeRequested(int newWidth)
    signal closeFolderRequested
    signal refreshFolderRequested
    signal folderToggled(string dirPath)
    signal fileOpenRequested(string filePath)
    signal createFileRequested(string dirPath)
    signal createFolderRequested(string dirPath)
    signal renameEntryRequested(string path, string currentName, bool isDir)
    signal deleteEntryRequested(string path, string name, bool isDir)
    signal copyPathRequested(string path)
    signal revealPathRequested(string path)
    signal contextMenuClosed

    readonly property real uiScale: Math.max(0.8, Math.min(1.5, scalePercent / 100.0))
    readonly property int rowHeight: Math.round(28 * uiScale)
    readonly property int headerHeight: Math.round(30 * uiScale)
    readonly property int headerFontSize: Math.round(11 * uiScale)
    readonly property int itemFontSize: Math.round(12 * uiScale)
    readonly property int itemIconSize: Math.round(14 * uiScale)
    readonly property int chevronSize: Math.round(11 * uiScale)
    readonly property int closeBtnSize: Math.round(18 * uiScale)
    readonly property int indentStep: Math.round(13 * uiScale)
    readonly property bool hasFolder: workspaceRoot !== ""
    readonly property bool contextMenuOpen: sidebarMenu.opened

    function parentDirOf(filePath) {
        if (!filePath || filePath === "") {
            return "";
        }
        const fwd = filePath.lastIndexOf("/");
        const bck = filePath.lastIndexOf("\\");
        const idx = Math.max(fwd, bck);
        if (idx === 0) {
            return filePath.slice(0, 1);
        }
        if (idx === 2 && filePath[1] === ":") {
            return filePath.slice(0, 3);
        }
        return idx > 0 ? filePath.slice(0, idx) : "";
    }

    function closeContextMenu() {
        sidebarMenu.close();
    }

    function isActionEnabled(actionId) {
        return !root.disabledContextActions || root.disabledContextActions.indexOf(actionId) === -1;
    }

    function buildContextActions(ctx) {
        const items = [];
        const hasPath = !!(ctx.path && ctx.path !== "");
        const targetDir = ctx.source === "folderEmpty" ? root.workspaceRoot : (ctx.isDir ? ctx.path : (hasPath ? parentDirOf(ctx.path) : (ctx.source === "openTab" ? "" : root.workspaceRoot)));

        if (targetDir !== "") {
            items.push({
                id: "newFile",
                group: "create",
                label: root.ui.ctxNewFile || "New File...",
                dir: targetDir,
                danger: false
            });
            items.push({
                id: "newFolder",
                group: "create",
                label: root.ui.ctxNewFolder || "New Folder...",
                dir: targetDir,
                danger: false
            });
        }
        if (ctx.source !== "folderEmpty" && hasPath) {
            items.push({
                id: "rename",
                group: "edit",
                label: root.ui.ctxRename || "Rename...",
                path: ctx.path,
                name: ctx.name,
                isDir: !!ctx.isDir,
                danger: false
            });
        }
        if (hasPath) {
            items.push({
                id: "copyPath",
                group: "path",
                label: root.ui.ctxCopyPath || "Copy Path",
                path: ctx.path,
                danger: false
            });
            items.push({
                id: "reveal",
                group: "path",
                label: root.ui.ctxReveal || "Show in Folder",
                path: ctx.path,
                danger: false
            });
        }
        if (ctx.source !== "folderEmpty" && hasPath) {
            items.push({
                id: "delete",
                group: "danger",
                label: root.ui.ctxDeleteFile || "Delete",
                path: ctx.path,
                name: ctx.name,
                isDir: !!ctx.isDir,
                danger: true
            });
        }
        if (ctx.source === "openTab" && ctx.tabIndex >= 0) {
            items.push({
                id: "closeTab",
                group: "tab",
                label: root.ui.menuCloseTab || "Close Tab",
                tabIndex: ctx.tabIndex,
                danger: false
            });
        }

        const filtered = [];
        for (let i = 0; i < items.length; ++i) {
            if (isActionEnabled(items[i].id)) {
                filtered.push(items[i]);
            }
        }
        for (let i = 0; i < filtered.length; ++i) {
            filtered[i].sep = (i + 1 < filtered.length) && (filtered[i + 1].group !== filtered[i].group);
        }
        return filtered;
    }

    function openContextMenuAt(sourceItem, mx, my, ctx) {
        const actions = buildContextActions(ctx);
        if (actions.length === 0) {
            return;
        }
        sidebarMenu.menuItems = actions;
        const overlay = Overlay.overlay;
        const pos = overlay ? sourceItem.mapToItem(overlay, mx, my) : Qt.point(mx, my);
        const maxW = overlay ? overlay.width : root.width;
        const maxH = overlay ? overlay.height : root.height;
        sidebarMenu.openAt(pos.x, pos.y, maxW, maxH);
    }

    function triggerContextAction(item) {
        if (!item) {
            return;
        }
        if (item.id === "newFile") {
            root.createFileRequested(item.dir || "");
        } else if (item.id === "newFolder") {
            root.createFolderRequested(item.dir || "");
        } else if (item.id === "rename") {
            root.renameEntryRequested(item.path || "", item.name || "", !!item.isDir);
        } else if (item.id === "copyPath") {
            root.copyPathRequested(item.path || "");
        } else if (item.id === "reveal") {
            root.revealPathRequested(item.path || "");
        } else if (item.id === "delete") {
            root.deleteEntryRequested(item.path || "", item.name || "", !!item.isDir);
        } else if (item.id === "closeTab") {
            root.tabClosed(item.tabIndex);
        }
    }

    function svgUri(kind, col) {
        const hex = col.toString();
        let body = "";
        if (kind === "file") {
            body = '<path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z"/><path d="M14 2v6h6"/>';
        } else if (kind === "folder") {
            body = '<path d="M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/>';
        } else if (kind === "folderopen") {
            body = '<path d="m6 14 1.5-2.9A2 2 0 0 1 9.24 10H20a2 2 0 0 1 1.94 2.5l-1.54 6a2 2 0 0 1-1.95 1.5H4a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h3.9a2 2 0 0 1 1.69.9l.81 1.2a2 2 0 0 0 1.67.9H18a2 2 0 0 1 2 2v2"/>';
        } else if (kind === "chevronRight") {
            body = '<path d="m9 6 6 6-6 6"/>';
        } else if (kind === "chevronDown") {
            body = '<path d="m6 9 6 6 6-6"/>';
        }
        const svg = '<svg xmlns="http:\x2f\x2fwww.w3.org\x2f2000\x2fsvg" viewBox="0 0 24 24" fill="none" stroke="' + hex + '" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round">' + body + '</svg>';
        return "data:image/svg+xml;utf8," + encodeURIComponent(svg);
    }

    width: open ? Math.max(0, Math.min(preferredWidth, maxWidth)) : 0
    visible: width > 1
    onVisibleChanged: if (!visible)
        closeContextMenu()
    clip: true
    color: bgDrawer

    Item {
        width: parent.width
        height: parent.height

        Item {
            id: openFilesHeader
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: root.headerHeight

            Text {
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                text: root.ui.openFiles || "Open Files"
                color: root.fgMuted
                font.pixelSize: root.headerFontSize
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
        }

        ListView {
            id: fileList
            anchors.top: openFilesHeader.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 6
            anchors.rightMargin: 8
            height: root.hasFolder ? Math.min(contentHeight + 4, Math.min(root.rowHeight * 6, Math.max(0, parent.height - openFilesHeader.height - root.headerHeight - root.rowHeight * 3))) : Math.max(0, parent.height - openFilesHeader.height - 6)
            clip: true
            spacing: 2
            boundsBehavior: Flickable.StopAtBounds
            model: root.tabModel

            ScrollBar.vertical: ScrollBar {
                policy: ScrollBar.AsNeeded
                width: 4
                contentItem: Rectangle {
                    implicitWidth: 3
                    radius: 2
                    color: root.theme.scrollIdle || (root.darkMode ? "#3a3a42" : "#c1c6d0")
                }
            }

            delegate: Item {
                id: fileRow
                width: fileList.width
                height: root.rowHeight

                readonly property bool isActive: index === root.activeIndex
                readonly property bool hovered: rowMa.containsMouse || rowCloseBtn.hovered
                readonly property bool isDirty: session ? session.modified : false
                readonly property string rowPath: session ? session.filePath : ""
                readonly property string rowName: (session && session.filePath !== "") ? session.fileName : (root.ui.untitled || "Untitled")

                Rectangle {
                    anchors.fill: parent
                    radius: (root.radii && root.radii.bar !== undefined) ? root.radii.bar : 6
                    color: fileRow.isActive ? root.bgSurfaceElev : (rowMa.pressed ? root.borderSubtle : (fileRow.hovered ? root.bgHover : "transparent"))
                    border.width: 1
                    border.color: fileRow.isActive ? root.borderControl : "transparent"
                    Behavior on color { ColorAnimation { duration: 80; easing.type: Easing.OutQuad } }

                    Rectangle {
                        visible: fileRow.isActive
                        width: 2
                        height: Math.max(10, Math.round(parent.height * 0.5))
                        radius: 1
                        anchors.left: parent.left
                        anchors.leftMargin: 2
                        anchors.verticalCenter: parent.verticalCenter
                        color: root.fgMain
                    }
                }

                MouseArea {
                    id: rowMa
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: function (mouse) {
                        if (mouse.button === Qt.RightButton) {
                            root.openContextMenuAt(rowMa, mouse.x, mouse.y, {
                                source: "openTab",
                                path: fileRow.rowPath,
                                name: fileRow.rowName,
                                isDir: false,
                                tabIndex: index
                            });
                        } else if (mouse.button === Qt.MiddleButton) {
                            root.tabClosed(index);
                        } else {
                            root.tabActivated(index);
                        }
                    }
                }

                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.right: rowCloseBtn.left
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Math.max(5, Math.round(7 * root.uiScale))

                    Image {
                        width: root.itemIconSize
                        height: root.itemIconSize
                        sourceSize: Qt.size(root.itemIconSize * 2, root.itemIconSize * 2)
                        smooth: true
                        anchors.verticalCenter: parent.verticalCenter
                        source: root.svgUri("file", fileRow.isActive || fileRow.hovered ? root.fgMain : root.fgMuted)
                    }

                    Text {
                        width: Math.max(0, parent.width - root.itemIconSize - parent.spacing - (fileRow.isDirty ? (parent.spacing + 6) : 0))
                        elide: Text.ElideMiddle
                        text: fileRow.rowName
                        color: fileRow.isActive || fileRow.hovered ? root.fgMain : root.fgMuted
                        font.pixelSize: root.itemFontSize
                        font.weight: fileRow.isActive ? Font.DemiBold : Font.Normal
                        anchors.verticalCenter: parent.verticalCenter
                        Behavior on color { ColorAnimation { duration: 80; easing.type: Easing.OutQuad } }
                    }

                    Rectangle {
                        visible: fileRow.isDirty
                        width: 6
                        height: 6
                        radius: 3
                        anchors.verticalCenter: parent.verticalCenter
                        color: root.fgMain
                    }
                }

                M3Button {
                    id: rowCloseBtn
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    opacity: (fileRow.isActive || fileRow.hovered) ? 1 : 0
                    visible: opacity > 0.05
                    enabled: fileRow.isActive || fileRow.hovered
                    Behavior on opacity { NumberAnimation { duration: 80; easing.type: Easing.OutQuad } }
                    iconKind: "close"
                    iconOnly: true
                    ghost: true
                    dangerHover: true
                    buttonHeight: root.closeBtnSize
                    buttonWidth: root.closeBtnSize
                    iconSize: Math.max(9, Math.round(10 * root.uiScale))
                    radii: root.radii
                    cornerRadius: (root.radii && root.radii.btnSm !== undefined) ? root.radii.btnSm : 4
                    darkMode: root.darkMode
                    theme: root.theme
                    onClicked: root.tabClosed(index)
                }
            }
        }

        Item {
            id: folderSection
            visible: root.hasFolder
            anchors.top: fileList.bottom
            anchors.topMargin: 6
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom

            Rectangle {
                width: Math.max(0, parent.width - 16)
                height: 1
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                color: root.borderSubtle
            }

            Item {
                id: folderHeader
                anchors.top: parent.top
                anchors.topMargin: 4
                anchors.left: parent.left
                anchors.right: parent.right
                height: root.headerHeight

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.right: folderActions.left
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.workspaceName
                    color: root.fgMuted
                    font.pixelSize: root.headerFontSize
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                Row {
                    id: folderActions
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    M3Button {
                        iconKind: "refresh"
                        iconOnly: true
                        ghost: true
                        buttonHeight: root.closeBtnSize + 2
                        buttonWidth: root.closeBtnSize + 2
                        iconSize: Math.max(10, Math.round(12 * root.uiScale))
                        radii: root.radii
                        cornerRadius: (root.radii && root.radii.btnSm !== undefined) ? root.radii.btnSm : 4
                        darkMode: root.darkMode
                        theme: root.theme
                        tooltipText: root.ui.refreshFolderTip || "Refresh Folder"
                        onClicked: root.refreshFolderRequested()
                    }

                    M3Button {
                        iconKind: "close"
                        iconOnly: true
                        ghost: true
                        dangerHover: true
                        buttonHeight: root.closeBtnSize + 2
                        buttonWidth: root.closeBtnSize + 2
                        iconSize: Math.max(10, Math.round(11 * root.uiScale))
                        radii: root.radii
                        cornerRadius: (root.radii && root.radii.btnSm !== undefined) ? root.radii.btnSm : 4
                        darkMode: root.darkMode
                        theme: root.theme
                        tooltipText: root.ui.closeFolderTip || "Close Folder"
                        onClicked: root.closeFolderRequested()
                    }
                }
            }

            MouseArea {
                id: treeEmptyMa
                anchors.fill: treeList
                acceptedButtons: Qt.RightButton
                onClicked: function (mouse) {
                    if (mouse.button === Qt.RightButton && root.hasFolder) {
                        root.openContextMenuAt(treeEmptyMa, mouse.x, mouse.y, {
                            source: "folderEmpty",
                            path: root.workspaceRoot,
                            name: root.workspaceName,
                            isDir: true,
                            tabIndex: -1
                        });
                    }
                }
            }

            ListView {
                id: treeList
                anchors.top: folderHeader.bottom
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 6
                anchors.rightMargin: 8
                anchors.bottomMargin: 8
                clip: true
                spacing: 1
                boundsBehavior: Flickable.StopAtBounds
                model: root.folderEntries

                ScrollBar.vertical: ScrollBar {
                    policy: ScrollBar.AsNeeded
                    width: 4
                    contentItem: Rectangle {
                        implicitWidth: 3
                        radius: 2
                        color: root.theme.scrollIdle || (root.darkMode ? "#3a3a42" : "#c1c6d0")
                    }
                }

                delegate: Item {
                    id: treeRow
                    width: treeList.width
                    height: root.rowHeight

                    readonly property bool isDir: !!(modelData && modelData.isDir)
                    readonly property bool isExpanded: !!(modelData && modelData.expanded)
                    readonly property int depth: (modelData && modelData.depth) ? modelData.depth : 0
                    readonly property string entryPath: (modelData && modelData.path) ? modelData.path : ""
                    readonly property string entryName: (modelData && modelData.name) ? modelData.name : ""
                    readonly property bool isActiveFile: !isDir && root.activeFilePath !== "" && entryPath === root.activeFilePath
                    readonly property bool hovered: treeMa.containsMouse

                    Rectangle {
                        anchors.fill: parent
                        radius: (root.radii && root.radii.bar !== undefined) ? root.radii.bar : 6
                        color: treeRow.isActiveFile ? root.bgSurfaceElev : (treeMa.pressed ? root.borderSubtle : (treeRow.hovered ? root.bgHover : "transparent"))
                        border.width: 1
                        border.color: treeRow.isActiveFile ? root.borderControl : "transparent"
                        Behavior on color { ColorAnimation { duration: 80; easing.type: Easing.OutQuad } }

                        Rectangle {
                            visible: treeRow.isActiveFile
                            width: 2
                            height: Math.max(10, Math.round(parent.height * 0.5))
                            radius: 1
                            anchors.left: parent.left
                            anchors.leftMargin: 2
                            anchors.verticalCenter: parent.verticalCenter
                            color: root.fgMain
                        }
                    }

                    MouseArea {
                        id: treeMa
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: function (mouse) {
                            if (treeRow.entryPath === "") {
                                return;
                            }
                            if (mouse.button === Qt.RightButton) {
                                root.openContextMenuAt(treeMa, mouse.x, mouse.y, {
                                    source: "treeEntry",
                                    path: treeRow.entryPath,
                                    name: treeRow.entryName,
                                    isDir: treeRow.isDir,
                                    tabIndex: -1
                                });
                            } else if (treeRow.isDir) {
                                root.folderToggled(treeRow.entryPath);
                            } else {
                                root.fileOpenRequested(treeRow.entryPath);
                            }
                        }
                    }

                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: 8 + treeRow.depth * root.indentStep
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Math.max(4, Math.round(5 * root.uiScale))

                        Item {
                            width: root.chevronSize
                            height: root.chevronSize
                            anchors.verticalCenter: parent.verticalCenter

                            Image {
                                visible: treeRow.isDir
                                anchors.fill: parent
                                sourceSize: Qt.size(root.chevronSize * 2, root.chevronSize * 2)
                                smooth: true
                                source: visible ? root.svgUri(treeRow.isExpanded ? "chevronDown" : "chevronRight", treeRow.hovered ? root.fgMain : root.fgSub) : ""
                            }
                        }

                        Image {
                            width: root.itemIconSize
                            height: root.itemIconSize
                            sourceSize: Qt.size(root.itemIconSize * 2, root.itemIconSize * 2)
                            smooth: true
                            anchors.verticalCenter: parent.verticalCenter
                            source: root.svgUri(treeRow.isDir ? (treeRow.isExpanded ? "folderopen" : "folder") : "file", (treeRow.isActiveFile || treeRow.hovered) ? root.fgMain : (treeRow.isDir ? (root.theme.fgLabel || root.fgMain) : root.fgMuted))
                        }

                        Text {
                            width: Math.max(0, parent.width - root.chevronSize - root.itemIconSize - parent.spacing * 2)
                            elide: Text.ElideRight
                            text: treeRow.entryName
                            color: (treeRow.isActiveFile || treeRow.hovered) ? root.fgMain : root.fgMuted
                            font.pixelSize: root.itemFontSize
                            font.weight: treeRow.isActiveFile ? Font.DemiBold : Font.Normal
                            anchors.verticalCenter: parent.verticalCenter
                            Behavior on color { ColorAnimation { duration: 80; easing.type: Easing.OutQuad } }
                        }
                    }
                }
            }
        }
    }

    Popup {
        id: sidebarMenu
        parent: Overlay.overlay
        property var menuItems: []
        readonly property real estimatedContentHeight: {
            const n = menuItems ? menuItems.length : 0;
            if (n === 0) {
                return 0;
            }
            let h = n * 28 + Math.max(0, n - 1) * 2;
            for (let i = 0; i < n; ++i) {
                if (menuItems[i] && menuItems[i].sep) {
                    h += 3;
                }
            }
            return h;
        }
        readonly property real maxMenuHeight: Math.max(40, (Overlay.overlay ? Overlay.overlay.height : root.height) - 12)

        function openAt(px, py, maxW, maxH) {
            const menuW = Math.min(220, Math.max(120, maxW - 12));
            const menuH = Math.min(estimatedContentHeight + padding * 2, Math.max(40, maxH - 12));
            width = menuW;
            x = Math.max(6, Math.min(px, maxW - menuW - 6));
            y = Math.max(6, Math.min(py, maxH - menuH - 6));
            open();
        }

        onClosed: root.contextMenuClosed()
        width: 210
        height: Math.min((sidebarMenuCol.implicitHeight > 0 ? sidebarMenuCol.implicitHeight : estimatedContentHeight) + padding * 2, maxMenuHeight)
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
            id: sidebarMenuFlick
            clip: true
            contentWidth: width
            contentHeight: sidebarMenuCol.implicitHeight
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: sidebarMenuCol
                width: sidebarMenuFlick.width
                spacing: 2

                Repeater {
                    model: sidebarMenu.menuItems

                    delegate: Column {
                        width: sidebarMenuCol.width
                        spacing: 2

                        Rectangle {
                            width: parent.width
                            height: 28
                            radius: (root.radii && root.radii.btn !== undefined) ? root.radii.btn : 5
                            color: modelData.danger ? (menuItemMa.pressed ? (root.theme.btnFillDanger || (root.darkMode ? "#34e5534b" : "#22e04840")) : (menuItemMa.containsMouse ? (root.theme.btnFillDanger || (root.darkMode ? "#26e5534b" : "#1ae04840")) : "transparent")) : (menuItemMa.pressed ? (root.theme.bgPressed || (root.darkMode ? "#282b34" : "#d8dce5")) : (menuItemMa.containsMouse ? root.bgHover : "transparent"))
                            border.width: 1
                            border.color: menuItemMa.containsMouse ? (modelData.danger ? (root.theme.danger || "#e0554d") : root.borderControl) : "transparent"
                            Behavior on color { ColorAnimation { duration: 80; easing.type: Easing.OutQuad } }
                            Behavior on border.color { ColorAnimation { duration: 80; easing.type: Easing.OutQuad } }

                            Text {
                                anchors.left: parent.left
                                anchors.leftMargin: 10
                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                elide: Text.ElideRight
                                text: modelData.label || ""
                                color: (modelData.danger && menuItemMa.containsMouse) ? (root.theme.danger || "#e0554d") : root.fgMain
                                font.pixelSize: 12
                            }

                            MouseArea {
                                id: menuItemMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    const act = modelData;
                                    sidebarMenu.close();
                                    root.triggerContextAction(act);
                                }
                            }
                        }

                        Rectangle {
                            visible: !!modelData.sep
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

    Rectangle {
        width: (resizeMa.containsMouse || root.resizing) ? 2 : 1
        height: parent.height
        anchors.right: parent.right
        color: (resizeMa.containsMouse || root.resizing) ? root.borderFocus : root.borderSubtle
        Behavior on color { ColorAnimation { duration: 90; easing.type: Easing.OutQuad } }
        Behavior on width { NumberAnimation { duration: 90; easing.type: Easing.OutQuad } }
    }

    MouseArea {
        id: resizeMa
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        width: 6
        hoverEnabled: true
        cursorShape: Qt.SizeHorCursor
        property real pressScreenX: 0
        property int startWidth: 180

        onPressed: function (mouse) {
            root.resizing = true;
            pressScreenX = mapToGlobal(mouse.x, 0).x;
            startWidth = root.width;
        }
        onPositionChanged: function (mouse) {
            if (pressed) {
                const gx = mapToGlobal(mouse.x, 0).x;
                const cap = Math.min(480, Math.max(140, root.maxWidth));
                const nextW = Math.max(140, Math.min(cap, Math.round(startWidth + (gx - pressScreenX))));
                root.resizeRequested(nextW);
            }
        }
        onReleased: root.resizing = false
        onCanceled: root.resizing = false
    }
}
