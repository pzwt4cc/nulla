import QtQuick
import QtQuick.Controls
import Nulla 1.0

ApplicationWindow {
    id: win

    visible: true
    width: 900
    height: 620
    minimumWidth: 520
    minimumHeight: 360
    flags: Qt.Window | Qt.FramelessWindowHint
    color: "transparent"
    title: ((editorBackend.activeTab && editorBackend.activeTab.modified) ? "* " : "") + ((editorBackend.activeTab && editorBackend.activeTab.filePath !== "") ? editorBackend.activeTab.fileName : (win.ui.untitled || "Untitled")) + " — Nulla"

    property bool forceClose: false
    property string pendingAction: ""
    property int pendingTabIndex: -1
    property string pendingPath: ""
    property var pendingDiscardTabs: []
    property var pendingCloseQueue: []
    property real menuAnchorX: 0
    property bool savedRecently: false

    readonly property bool dark: editorBackend.effectiveDark
    readonly property var theme: editorBackend.theme
    readonly property var ui: editorBackend.ui
    readonly property int cornerMode: editorBackend.cornerRadiusMode
    readonly property var radii: ({
        win: cornerMode === 3 ? 2 : (cornerMode === 2 ? 3 : (cornerMode === 1 ? 5 : 7)),
        modal: cornerMode === 3 ? 4 : (cornerMode === 2 ? 6 : (cornerMode === 1 ? 8 : 12)),
        toast: cornerMode === 3 ? 4 : (cornerMode === 2 ? 6 : (cornerMode === 1 ? 8 : 11)),
        box: cornerMode === 3 ? 3 : (cornerMode === 2 ? 5 : (cornerMode === 1 ? 7 : 10)),
        themeCard: cornerMode === 3 ? 3 : (cornerMode === 2 ? 5 : (cornerMode === 1 ? 7 : 12)),
        themeMini: cornerMode === 3 ? 2 : (cornerMode === 2 ? 3 : (cornerMode === 1 ? 5 : 8)),
        popup: cornerMode === 3 ? 2 : (cornerMode === 2 ? 4 : (cornerMode === 1 ? 5 : 7)),
        tab: cornerMode === 3 ? 2 : (cornerMode === 2 ? 3 : (cornerMode === 1 ? 5 : 7)),
        bar: cornerMode === 3 ? 2 : (cornerMode === 2 ? 3 : (cornerMode === 1 ? 4 : 6)),
        btn: cornerMode === 3 ? 2 : (cornerMode === 2 ? 3 : (cornerMode === 1 ? 4 : 5)),
        btnSm: cornerMode === 3 ? 1 : (cornerMode === 2 ? 2 : (cornerMode === 1 ? 3 : 4)),
        btnMd: cornerMode === 3 ? 2 : (cornerMode === 2 ? 4 : (cornerMode === 1 ? 5 : 8)),
        btnLg: cornerMode === 3 ? 2 : (cornerMode === 2 ? 4 : (cornerMode === 1 ? 5 : 9)),
        switchTrack: cornerMode === 3 ? 3 : (cornerMode === 2 ? 5 : (cornerMode === 1 ? 7 : 10)),
        switchThumb: cornerMode === 3 ? 2 : (cornerMode === 2 ? 3 : (cornerMode === 1 ? 5 : 7))
    })
    readonly property bool expandedMode: editorBackend.layoutMode === 1
    readonly property color bgShell: theme.bgShell || (dark ? "#0d0e11" : "#ebedf2")
    readonly property color bgHeader: theme.bgHeader || (dark ? "#0d0e11" : "#ebedf2")
    readonly property color bgEditor: theme.bgEditor || (dark ? "#16181e" : "#ffffff")
    readonly property color bgGutter: theme.bgGutter || (dark ? "#121318" : "#f5f6f9")
    readonly property color bgDrawer: theme.bgDrawer || (dark ? "#101217" : "#f2f4f8")
    readonly property color bgSurfaceElev: theme.bgSurfaceElev || (dark ? "#1c1f27" : "#ffffff")
    readonly property color bgHover: theme.bgHover || (dark ? "#252934" : "#e2e5ed")
    readonly property color bgLineHighlight: theme.bgLineHighlight || (dark ? "#1f232c" : "#eff2f8")
    readonly property color borderSubtle: theme.borderSubtle || (dark ? "#222630" : "#dadde6")
    readonly property color borderControl: theme.borderControl || (dark ? "#313644" : "#c6ccd8")
    readonly property color borderHover: theme.borderHover || (dark ? "#52596d" : "#8b93a5")
    readonly property color borderFocus: theme.borderFocus || (dark ? "#6e768b" : "#687183")
    readonly property color fgMain: theme.fgMain || (dark ? "#f0f2f6" : "#14161a")
    readonly property color fgMuted: theme.fgMuted || (dark ? "#9ca3b4" : "#565e6d")
    readonly property color fgGutter: theme.fgGutter || (dark ? "#565d6e" : "#8c93a3")
    readonly property color selBg: theme.selBg || (dark ? "#2e3d59" : "#cde0ff")

    readonly property var activePane: mainEditorPane
    readonly property bool modalOpen: confirmModal.open || settingsModal.open || languageModal.open || menuPopup.opened || tabContextMenu.opened || (activePane ? activePane.contextMenuOpen : false) || openFilesDrawer.contextMenuOpen || tabBar.tabsMenuOpened

    Timer {
        id: savedTimer
        interval: 2200
        onTriggered: win.savedRecently = false
    }

    Timer {
        id: matchStatsTimer
        interval: 50
        onTriggered: win.updateMatchStats()
    }

    EditorBackend {
        id: editorBackend
        onActiveTabChanged: {
            win.savedRecently = false;
            savedTimer.stop();
            if (findBar.open && !findBar.gotoMode) {
                updateMatchStats();
            }
            if (!win.modalOpen && !findBar.open) {
                focusActiveEditor();
                Qt.callLater(function () {
                    if (!win.modalOpen && !findBar.open) {
                        focusActiveEditor();
                    }
                });
            }
        }
        onFileSaved: function (index) {
            if (index === editorBackend.activeTabIndex) {
                win.savedRecently = true;
                savedTimer.restart();
            }
        }
        onErrorOccurred: function (title, message) {
            confirmModal.confirmOnly = false;
            confirmModal.inputMode = false;
            confirmModal.dangerConfirm = false;
            confirmModal.errorOnly = true;
            confirmModal.title = title;
            confirmModal.message = message;
            confirmModal.open = true;
        }
        onActivateWindowRequested: {
            win.show();
            if (win.visibility === Window.Minimized) {
                win.showNormal();
            }
            win.raise();
            win.requestActivate();
            if (!win.modalOpen && !findBar.open) {
                win.focusActiveEditor();
            }
        }
    }

    Connections {
        target: editorBackend.activeTab
        function onModifiedChanged() {
            if (editorBackend.activeTab && editorBackend.activeTab.modified) {
                win.savedRecently = false;
                savedTimer.stop();
            }
        }
        function onDocumentLoaded() {
            win.savedRecently = false;
            savedTimer.stop();
        }
        function onContentChanged() {
            if (findBar.open && !findBar.gotoMode) {
                matchStatsTimer.restart();
            }
        }
        function onSelectionChanged() {
            if (findBar.open && !findBar.gotoMode) {
                matchStatsTimer.restart();
            }
        }
    }

    Component.onCompleted: {
        if (initialFilesArg && initialFilesArg.length > 0) {
            editorBackend.setInitialFiles(initialFilesArg);
        }
        focusActiveEditor();
    }

    function focusActiveEditor() {
        mainEditorPane.focusEditor();
    }

    function restoreWorkspaceFocus() {
        if (findBar.open) {
            findBar.restoreFocus();
        } else {
            focusActiveEditor();
        }
    }

    function openFindBar(replaceMode, gotoMode) {
        findBar.gotoMode = !!gotoMode;
        findBar.replaceMode = !gotoMode && !!replaceMode;
        findBar.open = true;
        const sel = (!gotoMode && editorBackend.activeTab) ? editorBackend.activeTab.selectedText() : "";
        if (!gotoMode && sel !== "" && sel.length <= 256 && sel.indexOf("\n") === -1 && sel.indexOf("\u2029") === -1) {
            findBar.query = sel;
            findBar.focusInput(sel, false);
        } else {
            findBar.focusInput("", !!gotoMode);
        }
        if (!gotoMode) {
            updateMatchStats();
        }
    }

    function closeFindBar() {
        matchStatsTimer.stop();
        findBar.open = false;
        focusActiveEditor();
    }

    function updateMatchStats() {
        matchStatsTimer.stop();
        if (!findBar.open || findBar.gotoMode || !editorBackend.activeTab || findBar.query === "") {
            findBar.matchCurrent = 0;
            findBar.matchTotal = 0;
            return;
        }
        const st = editorBackend.activeTab.matchStats(findBar.query, findBar.caseSensitive);
        findBar.matchCurrent = st.current;
        findBar.matchTotal = st.total;
    }

    function findNext(backward) {
        if (findBar.gotoMode) {
            return;
        }
        if (!editorBackend.activeTab || findBar.query === "") {
            updateMatchStats();
            return;
        }
        if (editorBackend.activeTab.findNext(findBar.query, backward, findBar.caseSensitive)) {
            mainEditorPane.ensureCursorVisible();
        }
        updateMatchStats();
    }

    function replaceOne(replacement) {
        if (!editorBackend.activeTab || findBar.query === "") {
            return;
        }
        if (editorBackend.activeTab.replaceMatch(findBar.query, replacement, findBar.caseSensitive)) {
            mainEditorPane.ensureCursorVisible();
        }
        updateMatchStats();
    }

    function replaceAll(replacement) {
        if (!editorBackend.activeTab || findBar.query === "") {
            return;
        }
        editorBackend.activeTab.replaceAllMatches(findBar.query, replacement, findBar.caseSensitive);
        updateMatchStats();
    }

    function localizedTabName(index) {
        const name = editorBackend.tabFileName(index);
        return name === "Untitled" ? (win.ui.untitled || "Untitled") : name;
    }

    function requestCloseTab(index) {
        if (editorBackend.tabCount === 1 && editorBackend.isActivePristineUntitled()) {
            win.close();
            return;
        }
        if (editorBackend.isTabModified(index)) {
            win.pendingAction = "closeTab";
            win.pendingTabIndex = index;
            confirmModal.errorOnly = false;
            confirmModal.confirmOnly = false;
            confirmModal.inputMode = false;
            confirmModal.dangerConfirm = false;
            confirmModal.title = win.ui.confirmUnsavedTitle || "Unsaved changes";
            confirmModal.message = (win.ui.confirmClosePrefix || 'Save changes to "') + localizedTabName(index) + (win.ui.confirmCloseSuffix || '" before closing?');
            confirmModal.open = true;
            return;
        }
        editorBackend.closeTabImmediate(index);
    }

    function requestCloseOtherTabs(keepIndex) {
        const queue = [];
        for (let i = editorBackend.tabCount - 1; i >= 0; --i) {
            if (i !== keepIndex) {
                queue.push(i);
            }
        }
        win.pendingCloseQueue = queue;
        processBatchClose();
    }

    function requestCloseTabsRight(fromIndex) {
        const queue = [];
        for (let i = editorBackend.tabCount - 1; i > fromIndex; --i) {
            queue.push(i);
        }
        win.pendingCloseQueue = queue;
        processBatchClose();
    }

    function processBatchClose() {
        const queue = win.pendingCloseQueue ? win.pendingCloseQueue.slice() : [];
        while (queue.length > 0) {
            const idx = queue[0];
            if (editorBackend.isTabModified(idx)) {
                editorBackend.activateTab(idx);
                win.pendingCloseQueue = queue;
                win.pendingAction = "closeBatch";
                win.pendingTabIndex = idx;
                confirmModal.errorOnly = false;
                confirmModal.confirmOnly = false;
                confirmModal.inputMode = false;
                confirmModal.dangerConfirm = false;
                confirmModal.title = win.ui.confirmUnsavedTitle || "Unsaved changes";
                confirmModal.message = (win.ui.confirmClosePrefix || 'Save changes to "') + localizedTabName(idx) + (win.ui.confirmCloseSuffix || '" before closing?');
                confirmModal.open = true;
                return;
            }
            queue.shift();
            editorBackend.closeTabImmediate(idx);
        }
        win.pendingCloseQueue = [];
        focusActiveEditor();
    }

    function nextPendingDirtyTab() {
        const count = editorBackend.tabCount;
        for (let i = 0; i < count; ++i) {
            if (editorBackend.isTabModified(i) && win.pendingDiscardTabs.indexOf(i) === -1) {
                return i;
            }
        }
        return -1;
    }

    function requestQuit() {
        const dirtyIdx = nextPendingDirtyTab();
        if (dirtyIdx >= 0) {
            editorBackend.activateTab(dirtyIdx);
            win.pendingAction = "quitApp";
            win.pendingTabIndex = dirtyIdx;
            confirmModal.errorOnly = false;
            confirmModal.confirmOnly = false;
            confirmModal.inputMode = false;
            confirmModal.dangerConfirm = false;
            confirmModal.title = win.ui.confirmUnsavedTitle || "Unsaved changes";
            confirmModal.message = (win.ui.confirmClosePrefix || 'Save changes to "') + localizedTabName(dirtyIdx) + (win.ui.confirmExitSuffix || '" before exiting?');
            confirmModal.open = true;
            return;
        }
        win.pendingDiscardTabs = [];
        win.forceClose = true;
        win.close();
    }

    function requestUpdateRestart() {
        const dirtyIdx = nextPendingDirtyTab();
        if (dirtyIdx >= 0) {
            editorBackend.activateTab(dirtyIdx);
            win.pendingAction = "applyUpdate";
            win.pendingTabIndex = dirtyIdx;
            confirmModal.errorOnly = false;
            confirmModal.confirmOnly = false;
            confirmModal.inputMode = false;
            confirmModal.dangerConfirm = false;
            confirmModal.title = win.ui.confirmUnsavedTitle || "Unsaved changes";
            confirmModal.message = (win.ui.confirmClosePrefix || 'Save changes to "') + localizedTabName(dirtyIdx) + (win.ui.confirmExitSuffix || '" before exiting?');
            confirmModal.open = true;
            return;
        }
        win.pendingDiscardTabs = [];
        if (editorBackend.updater && editorBackend.updater.installAndRestart()) {
            win.forceClose = true;
            win.close();
            Qt.quit();
        }
    }

    function openEntryPrompt(action, targetPath, title, initialValue, confirmLabel) {
        win.pendingAction = action;
        win.pendingPath = targetPath;
        confirmModal.errorOnly = false;
        confirmModal.confirmOnly = true;
        confirmModal.dangerConfirm = false;
        confirmModal.inputMode = true;
        confirmModal.inputText = initialValue;
        confirmModal.inputPlaceholder = win.ui.namePlaceholder || "Enter name...";
        confirmModal.confirmText = confirmLabel;
        confirmModal.title = title;
        confirmModal.message = "";
        confirmModal.open = true;
    }

    function requestDeleteEntry(path, name, isDir) {
        if (!path || path === "") {
            return;
        }
        if (!editorBackend.confirmDelete) {
            editorBackend.deleteEntry(path);
            return;
        }
        win.pendingAction = "deleteEntry";
        win.pendingPath = path;
        confirmModal.errorOnly = false;
        confirmModal.confirmOnly = true;
        confirmModal.dangerConfirm = true;
        confirmModal.inputMode = false;
        confirmModal.confirmText = win.ui.ctxDeleteFile || "Delete";
        confirmModal.title = win.ui.confirmDeleteTitle || "Confirm Delete";
        const perm = editorBackend.deleteMode === 1;
        const prefix = perm ? (win.ui.confirmDeletePermPrefix || "Permanently delete \"") : (win.ui.confirmDeleteTrashPrefix || "Move \"");
        const suffix = perm ? (win.ui.confirmDeletePermSuffix || "\"?") : (win.ui.confirmDeleteTrashSuffix || "\" to Trash?");
        confirmModal.message = prefix + name + suffix;
        confirmModal.open = true;
    }

    function continuePendingAction() {
        const act = win.pendingAction;
        const idx = win.pendingTabIndex;
        win.pendingAction = "";
        win.pendingTabIndex = -1;
        if (act === "closeTab") {
            editorBackend.closeTabImmediate(idx);
            focusActiveEditor();
        } else if (act === "closeBatch") {
            const queue = win.pendingCloseQueue ? win.pendingCloseQueue.slice() : [];
            if (queue.length > 0 && queue[0] === idx) {
                queue.shift();
            }
            win.pendingCloseQueue = queue;
            editorBackend.closeTabImmediate(idx);
            processBatchClose();
        } else if (act === "quitApp") {
            requestQuit();
        } else if (act === "applyUpdate") {
            requestUpdateRestart();
        }
    }

    onClosing: function (close) {
        if (!win.forceClose && editorBackend.firstModifiedTabIndex() >= 0) {
            close.accepted = false;
            requestQuit();
        }
    }

    Shortcut {
        enabled: !win.modalOpen
        sequence: "Ctrl+T"
        onActivated: editorBackend.newTab()
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Ctrl+N"
        onActivated: editorBackend.newTab()
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Ctrl+O"
        onActivated: editorBackend.openFileDialog()
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Ctrl+Shift+O"
        onActivated: editorBackend.openFolderDialog()
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Ctrl+S"
        onActivated: editorBackend.saveFile()
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Ctrl+Shift+S"
        onActivated: editorBackend.saveFileAsDialog()
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Ctrl+W"
        onActivated: requestCloseTab(editorBackend.activeTabIndex)
    }
    Shortcut {
        enabled: !win.modalOpen && win.expandedMode
        sequence: "Ctrl+B"
        onActivated: editorBackend.sidebarOpen = !editorBackend.sidebarOpen
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Ctrl+Q"
        onActivated: requestQuit()
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Ctrl+Tab"
        onActivated: editorBackend.nextTab()
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Ctrl+Shift+Tab"
        onActivated: editorBackend.prevTab()
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Ctrl+Backtab"
        onActivated: editorBackend.prevTab()
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Ctrl+PgDown"
        onActivated: editorBackend.nextTab()
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Ctrl+PgUp"
        onActivated: editorBackend.prevTab()
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Ctrl+1"
        onActivated: editorBackend.activateTab(0)
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Ctrl+2"
        onActivated: editorBackend.activateTab(1)
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Ctrl+3"
        onActivated: editorBackend.activateTab(2)
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Ctrl+4"
        onActivated: editorBackend.activateTab(3)
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Ctrl+5"
        onActivated: editorBackend.activateTab(4)
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Ctrl+6"
        onActivated: editorBackend.activateTab(5)
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Ctrl+7"
        onActivated: editorBackend.activateTab(6)
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Ctrl+8"
        onActivated: editorBackend.activateTab(7)
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Ctrl+9"
        onActivated: editorBackend.activateTab(8)
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Ctrl+F"
        onActivated: openFindBar(false, false)
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Ctrl+H"
        onActivated: {
            if (findBar.open && !findBar.gotoMode && findBar.replaceMode) {
                findBar.replaceMode = false;
                findBar.restoreFocus();
            } else {
                openFindBar(true, false);
            }
        }
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Ctrl+G"
        onActivated: openFindBar(false, true)
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "F3"
        onActivated: findNext(false)
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Shift+F3"
        onActivated: findNext(true)
    }
    Shortcut {
        sequence: "Ctrl+,"
        onActivated: {
            if (confirmModal.open || languageModal.open) {
                return;
            }
            if (menuPopup.opened) {
                menuPopup.close();
            }
            if (tabContextMenu.opened) {
                tabContextMenu.close();
            }
            if (activePane && activePane.contextMenuOpen) {
                activePane.closeContextMenu();
            }
            if (openFilesDrawer.contextMenuOpen) {
                openFilesDrawer.closeContextMenu();
            }
            settingsModal.open = !settingsModal.open;
            if (!settingsModal.open) {
                restoreWorkspaceFocus();
            }
        }
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Ctrl++"
        onActivated: editorBackend.zoomIn()
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Ctrl+="
        onActivated: editorBackend.zoomIn()
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Ctrl+Shift+="
        onActivated: editorBackend.zoomIn()
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Ctrl+-"
        onActivated: editorBackend.zoomOut()
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Ctrl+0"
        onActivated: editorBackend.zoomReset()
    }
    Shortcut {
        enabled: !win.modalOpen
        sequence: "Alt+W"
        onActivated: editorBackend.wordWrap = !editorBackend.wordWrap
    }
    Shortcut {
        sequence: "F11"
        onActivated: {
            if (win.visibility === Window.FullScreen) {
                win.showNormal();
            } else {
                win.showFullScreen();
            }
        }
    }
    Shortcut {
        sequence: "Escape"
        onActivated: {
            if (confirmModal.open) {
                confirmModal.cancelled();
                return;
            } else if (languageModal.open) {
                languageModal.open = false;
            } else if (settingsModal.open && settingsModal.dropdownOpen) {
                settingsModal.closeDropdown();
                return;
            } else if (settingsModal.open) {
                settingsModal.open = false;
            } else if (tabBar.tabsMenuOpened) {
                tabBar.closeTabsMenu();
            } else if (menuPopup.opened) {
                menuPopup.close();
            } else if (tabContextMenu.opened) {
                tabContextMenu.close();
            } else if (openFilesDrawer.contextMenuOpen) {
                openFilesDrawer.closeContextMenu();
            } else if (activePane && activePane.contextMenuOpen) {
                activePane.closeContextMenu();
            } else if (findBar.open) {
                closeFindBar();
                return;
            }
            restoreWorkspaceFocus();
        }
    }

    Rectangle {
        id: shell
        anchors.fill: parent
        readonly property bool edgeToEdge: win.visibility === Window.Maximized || win.visibility === Window.FullScreen
        radius: edgeToEdge ? 0 : win.radii.win
        color: win.bgShell
        border.width: edgeToEdge ? 0 : 1
        border.color: win.borderSubtle
        clip: true

        Item {
            anchors.fill: parent
            anchors.margins: shell.edgeToEdge ? 0 : 1
            clip: true

            Item {
                id: headerHost
                enabled: !(settingsModal.open || confirmModal.open || languageModal.open)
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: win.expandedMode ? expandedHeader.implicitHeight : (topbar.implicitHeight + (tabBar.visible ? tabBar.implicitHeight : 0))
                clip: true

                TopBar {
                    id: topbar
                    radii: win.radii
                    visible: !win.expandedMode
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    darkMode: win.dark
                    theme: win.theme
                    activeTab: editorBackend.activeTab
                    showWindowControls: editorBackend.showWindowControls
                    isMaximized: win.visibility === Window.Maximized
                    menuOpened: menuPopup.opened
                    compactMode: editorBackend.minimalCompact
                    ui: win.ui
                    bgHeader: win.bgHeader
                    bgSurfaceElev: win.bgSurfaceElev
                    borderSubtle: win.borderSubtle
                    borderControl: win.borderControl
                    fgMain: win.fgMain
                    fgMuted: win.fgMuted

                    onMoveWindowRequested: win.startSystemMove()
                    onToggleMaximizeRequested: {
                        if (win.visibility === Window.Maximized) {
                            win.showNormal();
                        } else {
                            win.showMaximized();
                        }
                    }
                    onMinimizeRequested: win.showMinimized()
                    onCloseWindowRequested: win.requestQuit()
                    onNewTabRequested: editorBackend.newTab()
                    onOpenFileRequested: editorBackend.openFileDialog()
                    onSaveFileRequested: editorBackend.saveFile()
                    onFindRequested: {
                        if (findBar.open && !findBar.gotoMode && !findBar.replaceMode) {
                            closeFindBar();
                        } else {
                            openFindBar(false, false);
                        }
                    }
                    onSettingsRequested: settingsModal.open = true
                    onMenuToggleRequested: function (anchorX) {
                        win.menuAnchorX = anchorX;
                        if (menuPopup.opened) {
                            menuPopup.close();
                        } else {
                            menuPopup.open();
                        }
                    }
                }

                TabStrip {
                    id: tabBar
                    radii: win.radii
                    visible: !win.expandedMode && (editorBackend.tabCount > 1 || tabBar.height > 0.5)
                    anchors.top: topbar.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    compactMode: editorBackend.minimalCompact
                    windowHeight: win.height
                    darkMode: win.dark
                    theme: win.theme
                    tabModel: editorBackend.tabModel
                    tabCount: editorBackend.tabCount
                    activeIndex: editorBackend.activeTabIndex
                    ui: win.ui
                    bgShell: win.bgShell
                    bgEditor: win.bgEditor
                    bgHover: win.bgHover
                    borderSubtle: win.borderSubtle
                    borderControl: win.borderControl
                    borderHover: win.borderHover
                    fgMain: win.fgMain
                    fgMuted: win.fgMuted

                    onTabActivated: function (index) {
                        editorBackend.activateTab(index);
                    }
                    onTabClosed: function (index) {
                        requestCloseTab(index);
                    }
                    onTabMoved: function (from, to) {
                        editorBackend.moveTab(from, to);
                    }
                    onTabContextRequested: function (index, filePath, wx, wy) {
                        tabContextMenu.openAt(index, filePath, editorBackend.tabCount, wx, wy, win.width, win.height);
                    }
                    onNewTabRequested: editorBackend.newTab()
                }

                ExpandedHeader {
                    id: expandedHeader
                    radii: win.radii
                    visible: win.expandedMode
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    darkMode: win.dark
                    theme: win.theme
                    tabModel: editorBackend.tabModel
                    tabCount: editorBackend.tabCount
                    activeIndex: editorBackend.activeTabIndex
                    showWindowControls: editorBackend.showWindowControls
                    isMaximized: win.visibility === Window.Maximized
                    menuOpened: menuPopup.opened
                    iconSize: editorBackend.expandedIconSize
                    railWidth: leftRail.width
                    ui: win.ui
                    bgHeader: win.bgHeader
                    bgEditor: win.bgEditor
                    bgSurfaceElev: win.bgSurfaceElev
                    bgHover: win.bgHover
                    borderSubtle: win.borderSubtle
                    borderControl: win.borderControl
                    fgMain: win.fgMain
                    fgMuted: win.fgMuted

                    onMoveWindowRequested: win.startSystemMove()
                    onToggleMaximizeRequested: {
                        if (win.visibility === Window.Maximized) {
                            win.showNormal();
                        } else {
                            win.showMaximized();
                        }
                    }
                    onMinimizeRequested: win.showMinimized()
                    onCloseWindowRequested: win.requestQuit()
                    onTabActivated: function (index) {
                        editorBackend.activateTab(index);
                    }
                    onTabClosed: function (index) {
                        requestCloseTab(index);
                    }
                    onTabMoved: function (from, to) {
                        editorBackend.moveTab(from, to);
                    }
                    onTabContextRequested: function (index, filePath, wx, wy) {
                        tabContextMenu.openAt(index, filePath, editorBackend.tabCount, wx, wy, win.width, win.height);
                    }
                    onNewTabRequested: editorBackend.newTab()
                    onFindRequested: openFindBar(false, false)
                    onMenuToggleRequested: function (anchorX) {
                        win.menuAnchorX = anchorX;
                        if (menuPopup.opened) {
                            menuPopup.close();
                        } else {
                            menuPopup.open();
                        }
                    }
                }
            }

            Item {
                id: workspaceHost
                enabled: !(settingsModal.open || confirmModal.open || languageModal.open)
                x: 0
                y: headerHost.height
                width: parent.width
                height: Math.max(0, parent.height - headerHost.height - footerHost.height)
                clip: true

                LeftRail {
                    id: leftRail
                    radii: win.radii
                    visible: win.expandedMode
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    darkMode: win.dark
                    theme: win.theme
                    activeTab: editorBackend.activeTab
                    sidebarOpen: editorBackend.sidebarOpen
                    folderOpen: editorBackend.workspaceRoot !== ""
                    settingsOpen: settingsModal.open
                    iconSize: editorBackend.expandedIconSize
                    ui: win.ui
                    bgShell: win.bgShell
                    borderSubtle: win.borderSubtle
                    fgMain: win.fgMain

                    onToggleSidebarRequested: editorBackend.sidebarOpen = !editorBackend.sidebarOpen
                    onNewTabRequested: editorBackend.newTab()
                    onOpenFileRequested: editorBackend.openFileDialog()
                    onOpenFolderRequested: editorBackend.openFolderDialog()
                    onSaveFileRequested: editorBackend.saveFile()
                    onSettingsRequested: settingsModal.open = true
                }

                OpenFilesDrawer {
                    id: openFilesDrawer
                    radii: win.radii
                    open: win.expandedMode && editorBackend.sidebarOpen
                    preferredWidth: editorBackend.sidebarWidth
                    maxWidth: Math.max(0, workspaceHost.width - leftRail.width - 180)
                    scalePercent: editorBackend.sidebarScalePercent
                    visible: win.expandedMode && width > 1
                    anchors.left: leftRail.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    darkMode: win.dark
                    theme: win.theme
                    tabModel: editorBackend.tabModel
                    activeIndex: editorBackend.activeTabIndex
                    activeFilePath: editorBackend.activeTab ? editorBackend.activeTab.filePath : ""
                    workspaceRoot: editorBackend.workspaceRoot
                    workspaceName: editorBackend.workspaceName
                    folderEntries: editorBackend.folderEntries
                    ui: win.ui
                    bgDrawer: win.bgDrawer
                    bgHover: win.bgHover
                    bgSurfaceElev: win.bgSurfaceElev
                    borderSubtle: win.borderSubtle
                    borderControl: win.borderControl
                    fgMain: win.fgMain
                    fgMuted: win.fgMuted
                    fgSub: win.fgGutter

                    onTabActivated: function (index) {
                        editorBackend.activateTab(index);
                    }
                    onTabClosed: function (index) {
                        requestCloseTab(index);
                    }
                    onResizeRequested: function (newWidth) {
                        editorBackend.sidebarWidth = newWidth;
                    }
                    onContextMenuClosed: {
                        if (!win.modalOpen) {
                            win.restoreWorkspaceFocus();
                        }
                    }
                    onCloseFolderRequested: editorBackend.closeFolder()
                    onRefreshFolderRequested: editorBackend.refreshFolder()
                    onFolderToggled: function (dirPath) {
                        editorBackend.toggleFolderExpanded(dirPath);
                    }
                    onFileOpenRequested: function (filePath) {
                        editorBackend.loadFile(filePath, false);
                    }
                    onCreateFileRequested: function (dirPath) {
                        win.openEntryPrompt("createFile", dirPath, win.ui.dlgNewFileTitle || "New File", "", win.ui.btnCreate || "Create");
                    }
                    onCreateFolderRequested: function (dirPath) {
                        win.openEntryPrompt("createFolder", dirPath, win.ui.dlgNewFolderTitle || "New Folder", "", win.ui.btnCreate || "Create");
                    }
                    onRenameEntryRequested: function (path, currentName, isDir) {
                        win.openEntryPrompt("renameEntry", path, win.ui.dlgRenameTitle || "Rename", currentName, win.ui.btnRename || "Rename");
                    }
                    onDeleteEntryRequested: function (path, name, isDir) {
                        win.requestDeleteEntry(path, name, isDir);
                    }
                    onCopyPathRequested: function (path) {
                        editorBackend.copyToClipboard(path);
                    }
                    onRevealPathRequested: function (path) {
                        editorBackend.revealInFileManager(path);
                    }
                }

                Item {
                    id: mainColumn
                    x: win.expandedMode ? (openFilesDrawer.x + openFilesDrawer.width) : 0
                    y: 0
                    width: Math.max(0, parent.width - x)
                    height: parent.height
                    clip: true

                    FindBar {
                        id: findBar
                        radii: win.radii
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        darkMode: win.dark
                        theme: win.theme
                        totalLines: editorBackend.activeTab ? editorBackend.activeTab.lineCount : 1
                        ui: win.ui
                        bgGutter: win.bgGutter
                        bgEditor: win.bgEditor
                        bgSurfaceElev: win.bgSurfaceElev
                        borderSubtle: win.borderSubtle
                        borderControl: win.borderControl
                        borderFocus: win.borderFocus
                        fgMain: win.fgMain
                        fgMuted: win.fgMuted
                        fgGutter: win.fgGutter
                        selBg: win.selBg

                        onQueryEdited: matchStatsTimer.restart()
                        onCaseSensitiveChanged: {
                            if (open && !gotoMode) {
                                win.updateMatchStats();
                            }
                        }
                        onFindNextRequested: function (backward) {
                            findNext(backward);
                        }
                        onReplaceOneRequested: function (rep) {
                            replaceOne(rep);
                        }
                        onReplaceAllRequested: function (rep) {
                            replaceAll(rep);
                        }
                        onGotoLineRequested: function (ln) {
                            if (activePane) {
                                activePane.jumpToLine(ln);
                            }
                        }
                        onToggleReplaceRequested: findBar.replaceMode = !findBar.replaceMode
                        onClosed: closeFindBar()
                    }

                    BreadcrumbBar {
                        id: breadcrumbBar
                        visible: win.expandedMode
                        anchors.top: findBar.bottom
                        anchors.left: parent.left
                        anchors.right: parent.right
                        activeTab: editorBackend.activeTab
                        ui: win.ui
                        bgEditor: win.bgEditor
                        borderSubtle: win.borderSubtle
                        fgMain: win.fgMain
                        fgMuted: win.fgMuted
                        fgGutter: win.fgGutter
                    }

                    Item {
                        id: editorHost
                        readonly property real topY: win.expandedMode ? (breadcrumbBar.y + breadcrumbBar.height) : (findBar.y + findBar.height)
                        x: 0
                        y: topY
                        width: parent.width
                        height: Math.max(0, parent.height - topY)
                        clip: true

                        EditorPane {
                            id: mainEditorPane
                            radii: win.radii
                            anchors.fill: parent
                            session: editorBackend.activeTab
                            darkMode: win.dark
                            theme: win.theme
                            showLineNumbers: editorBackend.showLineNumbers
                            showIndentGuides: editorBackend.showIndentGuides
                            wordWrap: editorBackend.wordWrap
                            searchQuery: (findBar.open && !findBar.gotoMode) ? findBar.query : ""
                            searchCaseSensitive: findBar.caseSensitive
                            zoomPercent: editorBackend.zoomPercent
                            monoFontFamily: editorBackend.monoFontFamily
                            ui: win.ui
                            bgEditor: win.bgEditor
                            bgGutter: win.bgGutter
                            bgSurfaceElev: win.bgSurfaceElev
                            bgHover: win.bgHover
                            bgLineHighlight: win.bgLineHighlight
                            borderSubtle: win.borderSubtle
                            borderControl: win.borderControl
                            borderFocus: win.borderFocus
                            fgMain: win.fgMain
                            fgMuted: win.fgMuted
                            fgGutter: win.fgGutter
                            selBg: win.selBg

                            onZoomInRequested: editorBackend.zoomIn()
                            onZoomOutRequested: editorBackend.zoomOut()
                            onOpenFindRequested: openFindBar(false, false)
                            onOpenReplaceRequested: openFindBar(true, false)
                            onOpenGotoRequested: openFindBar(false, true)
                            onNewTabRequested: editorBackend.newTab()
                            onOpenFileRequested: editorBackend.openFileDialog()
                            onSaveFileRequested: editorBackend.saveFile()
                            onSaveAsRequested: editorBackend.saveFileAsDialog()
                            onCloseTabRequested: requestCloseTab(editorBackend.activeTabIndex)
                            onQuitRequested: requestQuit()
                            onToggleSettingsRequested: settingsModal.open = !settingsModal.open
                            onToggleWordWrapRequested: editorBackend.wordWrap = !editorBackend.wordWrap
                            onContextMenuClosed: {
                                if (!win.modalOpen) {
                                    win.restoreWorkspaceFocus();
                                }
                            }
                        }
                    }
                }
            }

            Item {
                id: footerHost
                enabled: !(settingsModal.open || confirmModal.open || languageModal.open)
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: win.expandedMode ? expandedStatusBar.implicitHeight : statusBar.implicitHeight
                clip: true

                StatusBar {
                    id: statusBar
                    radii: win.radii
                    visible: !win.expandedMode
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    darkMode: win.dark
                    theme: win.theme
                    activeTab: editorBackend.activeTab
                    zoomPercent: editorBackend.zoomPercent
                    selectedChars: editorBackend.activeTab ? editorBackend.activeTab.selectedChars : 0
                    savedIndicator: win.savedRecently
                    ui: win.ui
                    bgShell: win.bgShell
                    bgSurfaceElev: win.bgSurfaceElev
                    borderSubtle: win.borderSubtle
                    borderControl: win.borderControl
                    fgMain: win.fgMain
                    fgMuted: win.fgMuted
                    fgGutter: win.fgGutter

                    onGotoLineClicked: openFindBar(false, true)
                    onLanguageClicked: languageModal.open = true
                    onZoomInRequested: editorBackend.zoomIn()
                    onZoomOutRequested: editorBackend.zoomOut()
                    onZoomResetRequested: editorBackend.zoomReset()
                }

                ExpandedStatusBar {
                    id: expandedStatusBar
                    radii: win.radii
                    visible: win.expandedMode
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    darkMode: win.dark
                    theme: win.theme
                    activeTab: editorBackend.activeTab
                    zoomPercent: editorBackend.zoomPercent
                    selectedChars: editorBackend.activeTab ? editorBackend.activeTab.selectedChars : 0
                    savedIndicator: win.savedRecently
                    ui: win.ui
                    bgShell: win.bgShell
                    borderSubtle: win.borderSubtle
                    fgMain: win.fgMain
                    fgMuted: win.fgMuted
                    fgGutter: win.fgGutter

                    onGotoLineClicked: openFindBar(false, true)
                    onLanguageClicked: languageModal.open = true
                    onZoomInRequested: editorBackend.zoomIn()
                    onZoomOutRequested: editorBackend.zoomOut()
                    onZoomResetRequested: editorBackend.zoomReset()
                }
            }

            UpdateToast {
                id: updateToast
                radii: win.radii
                anchors.right: parent.right
                anchors.bottom: footerHost.top
                anchors.rightMargin: 14
                anchors.bottomMargin: 14
                z: 80
                darkMode: win.dark
                theme: win.theme
                ui: win.ui
                updater: editorBackend.updater
                suppressed: settingsModal.open || confirmModal.open || languageModal.open
                onRestartRequested: win.requestUpdateRestart()
            }
        }

        Popup {
            id: menuPopup
            x: win.menuAnchorX > 0 ? Math.max(8, Math.min(win.width - width - 8, win.menuAnchorX - width)) : Math.max(8, win.width - width - 10)
            y: Math.max(8, Math.min(win.height - height - 8, (win.expandedMode ? expandedHeader.implicitHeight : topbar.implicitHeight) - 2))
            width: Math.min(248, Math.max(120, win.width - 16))
            height: Math.min(menuCol.implicitHeight + padding * 2, Math.max(80, win.height - 16))
            padding: 6
            modal: true
            focus: true
            closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
            onClosed: {
                if (!win.modalOpen) {
                    win.restoreWorkspaceFocus();
                }
            }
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
                radius: win.radii.popup
                color: win.bgSurfaceElev
                border.width: 1
                border.color: win.borderControl
                clip: true

                Rectangle {
                    anchors.top: parent.top
                    anchors.topMargin: 1
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    height: 1
                    color: win.theme.sheen || (win.dark ? "#12ffffff" : "#80ffffff")
                }
            }

            contentItem: Flickable {
                id: menuFlick
                clip: true
                contentWidth: width
                contentHeight: menuCol.implicitHeight
                interactive: contentHeight > height
                boundsBehavior: Flickable.StopAtBounds

                ScrollBar.vertical: ScrollBar {
                    policy: ScrollBar.AsNeeded
                    width: 4
                    contentItem: Rectangle {
                        implicitWidth: 3
                        radius: 2
                        color: win.theme.scrollIdle || (win.dark ? "#3a3a42" : "#c1c6d0")
                    }
                }

                Column {
                    id: menuCol
                    width: menuFlick.width
                    spacing: 2

                    Repeater {
                        model: [
                            {
                                label: win.ui.menuNewTab || "New Tab",
                                shortcut: "Ctrl+T",
                                act: "new",
                                sep: false
                            },
                            {
                                label: win.ui.menuOpen || "Open...",
                                shortcut: "Ctrl+O",
                                act: "open",
                                sep: false
                            },
                            {
                                label: win.ui.menuOpenFolder || "Open Folder...",
                                shortcut: "Ctrl+Shift+O",
                                act: "openfolder",
                                sep: false
                            },
                            {
                                label: win.ui.menuSave || "Save",
                                shortcut: "Ctrl+S",
                                act: "save",
                                sep: false
                            },
                            {
                                label: win.ui.menuSaveAs || "Save As...",
                                shortcut: "Ctrl+Shift+S",
                                act: "saveas",
                                sep: false
                            },
                            {
                                label: win.ui.menuCloseTab || "Close Tab",
                                shortcut: "Ctrl+W",
                                act: "closetab",
                                sep: true
                            },
                            {
                                label: win.ui.menuFind || "Find...",
                                shortcut: "Ctrl+F",
                                act: "find",
                                sep: false
                            },
                            {
                                label: win.ui.menuReplace || "Replace...",
                                shortcut: "Ctrl+H",
                                act: "replace",
                                sep: false
                            },
                            {
                                label: win.ui.menuGoto || "Go to Line...",
                                shortcut: "Ctrl+G",
                                act: "goto",
                                sep: true
                            },
                            {
                                label: win.ui.menuZoomIn || "Zoom In",
                                shortcut: "Ctrl++",
                                act: "zoomin",
                                sep: false
                            },
                            {
                                label: win.ui.menuZoomOut || "Zoom Out",
                                shortcut: "Ctrl+-",
                                act: "zoomout",
                                sep: false
                            },
                            {
                                label: win.ui.menuZoomReset || "Reset Zoom",
                                shortcut: "Ctrl+0",
                                act: "zoomreset",
                                sep: true
                            },
                            {
                                label: win.ui.menuSettings || "Settings",
                                shortcut: "Ctrl+,",
                                act: "settings",
                                sep: false
                            },
                            {
                                label: win.ui.menuQuit || "Quit",
                                shortcut: "Ctrl+Q",
                                act: "quit",
                                sep: false
                            }
                        ]

                        delegate: Column {
                            width: menuCol.width
                            spacing: 2

                            Rectangle {
                                width: parent.width
                                height: 29
                                radius: win.radii.btn
                                color: rowMa.pressed ? (win.theme.bgPressed || (win.dark ? "#282b34" : "#d8dce5")) : (rowMa.containsMouse ? win.bgHover : "transparent")
                                border.width: 1
                                border.color: rowMa.containsMouse ? win.borderControl : "transparent"
                                Behavior on color { ColorAnimation { duration: 80; easing.type: Easing.OutQuad } }
                                Behavior on border.color { ColorAnimation { duration: 80; easing.type: Easing.OutQuad } }

                                Text {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 10
                                    anchors.right: menuShortcutLbl.left
                                    anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    elide: Text.ElideRight
                                    text: modelData.label
                                    color: win.fgMain
                                    font.pixelSize: 12
                                }

                                Text {
                                    id: menuShortcutLbl
                                    anchors.right: parent.right
                                    anchors.rightMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.shortcut
                                    color: win.fgGutter
                                    font.pixelSize: 11
                                }

                                MouseArea {
                                    id: rowMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const a = modelData.act;
                                        if (a === "settings")
                                            settingsModal.open = true;
                                        menuPopup.close();
                                        if (a === "new")
                                            editorBackend.newTab();
                                        else if (a === "open") {
                                            editorBackend.openFileDialog();
                                            if (!win.modalOpen && !findBar.open)
                                                win.focusActiveEditor();
                                        } else if (a === "openfolder") {
                                            editorBackend.openFolderDialog();
                                            if (!win.modalOpen && !findBar.open)
                                                win.focusActiveEditor();
                                        } else if (a === "save") {
                                            editorBackend.saveFile();
                                            if (!win.modalOpen && !findBar.open)
                                                win.focusActiveEditor();
                                        } else if (a === "saveas") {
                                            editorBackend.saveFileAsDialog();
                                            if (!win.modalOpen && !findBar.open)
                                                win.focusActiveEditor();
                                        }
                                        else if (a === "closetab")
                                            requestCloseTab(editorBackend.activeTabIndex);
                                        else if (a === "find")
                                            openFindBar(false, false);
                                        else if (a === "replace")
                                            openFindBar(true, false);
                                        else if (a === "goto")
                                            openFindBar(false, true);
                                        else if (a === "zoomin")
                                            editorBackend.zoomIn();
                                        else if (a === "zoomout")
                                            editorBackend.zoomOut();
                                        else if (a === "zoomreset")
                                            editorBackend.zoomReset();
                                        else if (a === "quit")
                                            requestQuit();
                                    }
                                }
                            }

                            Rectangle {
                                visible: modelData.sep
                                width: parent.width - 12
                                height: 1
                                anchors.horizontalCenter: parent.horizontalCenter
                                color: win.borderSubtle
                            }
                        }
                    }
                }
            }
        }

        Item {
            id: settingsModal
            anchors.fill: parent
            z: 150
            visible: open || keepLoaded
            property bool open: false
            property bool keepLoaded: false
            property int activeSettingsTab: 0
            readonly property bool dropdownOpen: settingsLoader.item ? settingsLoader.item.dropdownOpen : false
            onOpenChanged: {
                if (open) {
                    settingsUnloadTimer.stop();
                    keepLoaded = true;
                } else {
                    settingsUnloadTimer.restart();
                }
            }
            Timer {
                id: settingsUnloadTimer
                interval: 130
                onTriggered: settingsModal.keepLoaded = false
            }
            function closeDropdown() {
                if (settingsLoader.item) {
                    settingsLoader.item.closeDropdown();
                }
            }

            Loader {
                id: settingsLoader
                anchors.fill: parent
                active: settingsModal.open || settingsModal.keepLoaded
                sourceComponent: SettingsModal {
                    open: settingsModal.open
                    activeSettingsTab: settingsModal.activeSettingsTab
                    radii: win.radii
                    darkMode: win.dark
                    theme: win.theme
                    backend: editorBackend
                    ui: win.ui
                    onActiveSettingsTabChanged: settingsModal.activeSettingsTab = activeSettingsTab
                    onClosed: {
                        settingsModal.open = false;
                        restoreWorkspaceFocus();
                    }
                    onUpdateRestartRequested: win.requestUpdateRestart()
                }
            }
        }

        Item {
            id: languageModal
            anchors.fill: parent
            z: 160
            visible: open || keepLoaded
            property bool open: false
            property bool keepLoaded: false
            onOpenChanged: {
                if (open) {
                    langUnloadTimer.stop();
                    keepLoaded = true;
                } else {
                    langUnloadTimer.restart();
                }
            }
            Timer {
                id: langUnloadTimer
                interval: 130
                onTriggered: languageModal.keepLoaded = false
            }

            Loader {
                anchors.fill: parent
                active: languageModal.open || languageModal.keepLoaded
                sourceComponent: LanguageModal {
                    open: languageModal.open
                    radii: win.radii
                    darkMode: win.dark
                    theme: win.theme
                    backend: editorBackend
                    ui: win.ui
                    onClosed: {
                        languageModal.open = false;
                        restoreWorkspaceFocus();
                    }
                }
            }
        }

        TabContextMenu {
            id: tabContextMenu
            darkMode: win.dark
            theme: win.theme
            radii: win.radii
            ui: win.ui
            bgSurfaceElev: win.bgSurfaceElev
            bgHover: win.bgHover
            borderSubtle: win.borderSubtle
            borderControl: win.borderControl
            fgMain: win.fgMain
            fgGutter: win.fgGutter
            onClosed: {
                if (!win.modalOpen) {
                    win.restoreWorkspaceFocus();
                }
            }
            onCloseTabRequested: function (idx) {
                win.requestCloseTab(idx);
            }
            onCloseOtherTabsRequested: function (idx) {
                win.requestCloseOtherTabs(idx);
            }
            onCloseTabsRightRequested: function (idx) {
                win.requestCloseTabsRight(idx);
            }
            onCopyPathRequested: function (path) {
                editorBackend.copyToClipboard(path);
            }
        }

        ConfirmModal {
            id: confirmModal
            radii: win.radii
            darkMode: win.dark
            theme: win.theme
            ui: win.ui
            onCancelled: {
                open = false;
                win.pendingAction = "";
                win.pendingTabIndex = -1;
                win.pendingPath = "";
                win.pendingDiscardTabs = [];
                win.pendingCloseQueue = [];
                restoreWorkspaceFocus();
            }
            onConfirmed: function (val) {
                const act = win.pendingAction;
                const p = win.pendingPath;
                open = false;
                win.pendingAction = "";
                win.pendingPath = "";
                if (act === "createFile") {
                    editorBackend.createFile(p, val);
                } else if (act === "createFolder") {
                    editorBackend.createFolder(p, val);
                } else if (act === "renameEntry") {
                    editorBackend.renameEntry(p, val);
                } else if (act === "deleteEntry") {
                    editorBackend.deleteEntry(p);
                }
                restoreWorkspaceFocus();
            }
            onDiscarded: {
                open = false;
                if (win.pendingAction === "closeTab" || win.pendingAction === "closeBatch") {
                    editorBackend.discardTabChanges(win.pendingTabIndex);
                } else if (win.pendingTabIndex >= 0) {
                    const next = win.pendingDiscardTabs.slice();
                    next.push(win.pendingTabIndex);
                    win.pendingDiscardTabs = next;
                }
                win.continuePendingAction();
            }
            onSaved: {
                open = false;
                if (editorBackend.saveFile(win.pendingTabIndex)) {
                    win.continuePendingAction();
                } else {
                    win.pendingAction = "";
                    win.pendingTabIndex = -1;
                    win.pendingDiscardTabs = [];
                    win.pendingCloseQueue = [];
                    restoreWorkspaceFocus();
                }
            }
        }

        Rectangle {
            id: dropOverlay
            readonly property bool activeDrop: windowDropArea.dragOver && windowDropArea.containsDrag && !win.modalOpen
            anchors.fill: parent
            z: 140
            visible: activeDrop || opacity > 0.01
            opacity: activeDrop ? 1 : 0
            Behavior on opacity {
                NumberAnimation {
                    duration: 120
                    easing.type: Easing.OutCubic
                }
            }
            color: win.dark ? "#b80d0e11" : "#c8ebedf2"

            Rectangle {
                anchors.centerIn: parent
                width: Math.min(360, Math.max(220, parent.width - 48))
                height: dropOverlayCol.implicitHeight + 44
                radius: win.radii.modal
                color: win.bgSurfaceElev
                border.width: 2
                border.color: win.theme.accent || win.borderFocus

                Column {
                    id: dropOverlayCol
                    anchors.centerIn: parent
                    width: parent.width - 40
                    spacing: 8

                    Image {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 30
                        height: 30
                        sourceSize: Qt.size(60, 60)
                        smooth: true
                        source: {
                            const hex = (win.theme.accent || win.fgMain).toString();
                            const svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="' + hex + '" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z"/><path d="M14 2v6h6"/><path d="M12 18v-6M9.5 14.5 12 12l2.5 2.5"/></svg>';
                            return "data:image/svg+xml;utf8," + encodeURIComponent(svg);
                        }
                    }

                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        text: win.ui.dropHint || "Drop files or folders to open"
                        color: win.fgMain
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                    }

                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        text: win.ui.dropSubHint || "Files open in tabs, folders open in workspace"
                        color: win.fgMuted
                        font.pixelSize: 12
                    }
                }
            }
        }

        DropArea {
            id: windowDropArea
            anchors.fill: parent
            property bool dragOver: false
            onEntered: function (drag) {
                if (win.modalOpen || !drag.hasUrls) {
                    drag.accepted = false;
                    dragOver = false;
                    return;
                }
                dragOver = true;
            }
            onExited: dragOver = false
            onDropped: function (drop) {
                dragOver = false;
                if (win.modalOpen) {
                    return;
                }
                if (drop.hasUrls && drop.urls.length > 0) {
                    for (let i = 0; i < drop.urls.length; i++) {
                        const u = drop.urls[i].toString();
                        if (u.indexOf("file:") === 0 || u.indexOf("/") === 0) {
                            editorBackend.loadFile(u, true);
                        }
                    }
                }
            }
        }
    }

    MouseArea {
        visible: !shell.edgeToEdge
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.topMargin: 10
        anchors.bottomMargin: 10
        width: 5
        cursorShape: Qt.SizeHorCursor
        onPressed: win.startSystemResize(Qt.LeftEdge)
    }
    MouseArea {
        visible: !shell.edgeToEdge
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.topMargin: 10
        anchors.bottomMargin: 10
        width: 5
        cursorShape: Qt.SizeHorCursor
        onPressed: win.startSystemResize(Qt.RightEdge)
    }
    MouseArea {
        visible: !shell.edgeToEdge
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        height: 5
        cursorShape: Qt.SizeVerCursor
        onPressed: win.startSystemResize(Qt.TopEdge)
    }
    MouseArea {
        visible: !shell.edgeToEdge
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        height: 5
        cursorShape: Qt.SizeVerCursor
        onPressed: win.startSystemResize(Qt.BottomEdge)
    }
    MouseArea {
        visible: !shell.edgeToEdge
        anchors.left: parent.left
        anchors.top: parent.top
        width: 10
        height: 10
        cursorShape: Qt.SizeFDiagCursor
        onPressed: win.startSystemResize(Qt.LeftEdge | Qt.TopEdge)
    }
    MouseArea {
        visible: !shell.edgeToEdge
        anchors.right: parent.right
        anchors.top: parent.top
        width: 10
        height: 10
        cursorShape: Qt.SizeBDiagCursor
        onPressed: win.startSystemResize(Qt.RightEdge | Qt.TopEdge)
    }
    MouseArea {
        visible: !shell.edgeToEdge
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        width: 10
        height: 10
        cursorShape: Qt.SizeBDiagCursor
        onPressed: win.startSystemResize(Qt.LeftEdge | Qt.BottomEdge)
    }
    MouseArea {
        visible: !shell.edgeToEdge
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        width: 10
        height: 10
        cursorShape: Qt.SizeFDiagCursor
        onPressed: win.startSystemResize(Qt.RightEdge | Qt.BottomEdge)
    }
}
