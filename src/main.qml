/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.mauikit.controls as Maui
import org.maui.klash 1.0 as Klash

import "views"
import "components"

Maui.ApplicationWindow
{
    id: root

    // On macOS the window has no title bar of its own: the pages run up to
    // the top edge of the window and the system's window buttons sit on
    // them, as in apps with a sidebar. There the head bar does for a
    // toolbar, and drags the window by itself (Maui.ToolBar). Anywhere
    // else the title bar stays, and with a Qt that lacks the window flags
    // this takes (6.9).
    readonly property bool windowButtonsOnPage: Maui.Handy.isMac && Qt.ExpandedClientAreaHint !== undefined
    // What those buttons take: a strip along the top edge, reaching this
    // far in from the left corner (measured on macOS 26: x 9-69, y 9-23)
    readonly property int windowButtonsHeight: 32
    readonly property int windowButtonsWidth: 80
    // Room a head bar leaves at its left when the pages fill the window on
    // their own, with no sidebar: the window buttons would otherwise sit
    // on the bar's first button
    readonly property int headBarRoomForWindowButtons: windowButtonsOnPage && !isWide ? windowButtonsWidth : 0

    flags: windowButtonsOnPage
           ? (Qt.Window | Qt.ExpandedClientAreaHint | Qt.NoTitleBarBackgroundHint)
           : Qt.Window

    // The system would still write the window's title over the middle of
    // the head bar
    title: windowButtonsOnPage ? "" : "Klash"

    // Qt keeps a window's content clear of the title bar, by padding the
    // top of the control it puts around the content item. The pages are
    // laid out for the window buttons themselves, so they grow back into
    // that room (room there is none of anywhere else, nor in full screen)
    readonly property int titleBarRoom: contentItem.y

    // The pages need this much for their narrow layout
    minimumWidth: Kirigami.Units.gridUnit * 20
    // Wide enough to keep the sidebar and still leave the pages room for
    // their layouts: the sidebar is ten grid units wide, the pages need
    // twice that beside it. MauiKit's own breakpoint is lower, and between
    // the two the sidebar takes a third of the window and squeezes the pages
    isWide: width >= Kirigami.Units.gridUnit * 30

    // One accent for the whole UI. MauiKit draws selection, switches and
    // focus rings with its accent, the mode segments use the shared
    // interactive token: handing one to the other keeps them the same, and
    // the token is dark enough in the light theme for a selected row to
    // stand off the window and to carry light text
    Maui.Style.accentColor: Klash.KlashTheme.interactiveColor

    // Tab to select when the Data page is opened (snapshot/test hook)
    property int initialDataTab: -1

    // The five pages in Nav order. They all live for the session and take
    // turns being visible, so each keeps its own state: the group selected
    // in Proxies, the filter typed there, the tab open in Data.
    readonly property list<Item> pages: [_homePage, _proxiesPage, _profilesPage, _dataPage, _settingsPage]
    readonly property Item currentPage: root.pages[Klash.Nav.currentPageIndex]

    // The head bar's content height, the same on every page. Left alone the
    // bar takes the height of its tallest item, which differs from page to
    // page, and everything under it jumps at each page change. This is the
    // height of a button with an icon and a label, the tallest thing any
    // page puts there.
    readonly property int headBarContentHeight: Maui.Style.iconSizes.medium + Maui.Style.defaultPadding * 2

    function openPage(index, group)
    {
        // 0 = Home, 1 = Proxies, 2 = Profiles, 3 = Data, 4 = Settings
        // (mirrors the Nav page registry)
        if (index === 1 && group !== undefined && group.length > 0)
            _proxiesPage.currentGroup = group
        if (index === 3 && root.initialDataTab >= 0)
            _dataPage.initialTab = root.initialDataTab

        Klash.Nav.currentPageIndex = index
    }

    Maui.SideBarView
    {
        id: _sideBarView
        anchors.fill: parent
        // Up into the room Qt leaves for the title bar (see titleBarRoom)
        anchors.topMargin: -root.titleBarRoom

        sideBar.preferredWidth: Kirigami.Units.gridUnit * 10
        // The sidebar gives way exactly when the pages take their narrow
        // layout, which puts the navigation menu in the head bar instead
        // (MauiKit's own breakpoint is lower than that), and hides itself
        // rather than staying over the pages as a drawer
        sideBar.collapsed: !root.isWide
        sideBar.autoHide: true

        sideBarContent: DesktopSidebar
        {
            id: desktopSidebar
            topInset: root.windowButtonsOnPage ? root.windowButtonsHeight : 0
        }

        Item
        {
            anchors.fill: parent

            // No transition between the pages: each one carries its own
            // head bar, so fading the pages would fade the status chip too
            HomePage
            {
                id: _homePage
                anchors.fill: parent
                // 0 in the Nav page registry
                visible: Klash.Nav.currentPageIndex === 0
                headBar.preferredHeight: root.headBarContentHeight
                headBar.leftPadding: headBar.padding + root.headBarRoomForWindowButtons
                Maui.Controls.showCSD: true
            }

            ProxiesPage
            {
                id: _proxiesPage
                anchors.fill: parent
                // 1 in the Nav page registry
                visible: Klash.Nav.currentPageIndex === 1
                headBar.preferredHeight: root.headBarContentHeight
                headBar.leftPadding: headBar.padding + root.headBarRoomForWindowButtons
                Maui.Controls.showCSD: true
            }

            ProfilesPage
            {
                id: _profilesPage
                anchors.fill: parent
                // 2 in the Nav page registry
                visible: Klash.Nav.currentPageIndex === 2
                headBar.preferredHeight: root.headBarContentHeight
                headBar.leftPadding: headBar.padding + root.headBarRoomForWindowButtons
                Maui.Controls.showCSD: true
            }

            DataPage
            {
                id: _dataPage
                anchors.fill: parent
                // 3 in the Nav page registry
                visible: Klash.Nav.currentPageIndex === 3
                headBar.preferredHeight: root.headBarContentHeight
                headBar.leftPadding: headBar.padding + root.headBarRoomForWindowButtons
                Maui.Controls.showCSD: true
            }

            SettingsPage
            {
                id: _settingsPage
                anchors.fill: parent
                // 4 in the Nav page registry
                visible: Klash.Nav.currentPageIndex === 4
                headBar.preferredHeight: root.headBarContentHeight
                headBar.leftPadding: headBar.padding + root.headBarRoomForWindowButtons
                Maui.Controls.showCSD: true
            }
        }
    }

    // Where the title bar over the sidebar would be dragged from: the band
    // the window buttons leave at the top of the sidebar, where no row is.
    // The sidebar takes presses anywhere in it, so this lies on top. It is
    // only there with the window buttons and the sidebar in view, and
    // drags and double taps as Maui.ToolBar does it.
    Item
    {
        id: _sidebarDragStrip

        // Named for the snapshot harness (KLASH_SNAPSHOT_DRAG)
        objectName: "sidebarDragStrip"

        readonly property bool inView: root.windowButtonsOnPage && root.isWide

        visible: inView
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.topMargin: -root.titleBarRoom
        width: _sideBarView.sideBar.width
        height: root.windowButtonsHeight

        TapHandler
        {
            onTapped: if (tapCount === 2) root.toggleMaximized()

            gesturePolicy: TapHandler.DragThreshold
        }

        DragHandler
        {
            target: null
            grabPermissions: TapHandler.CanTakeOverFromAnything
            onActiveChanged: if (active) root.startSystemMove()
        }
    }

    // Keyboard shortcuts (docs/UX.md §3.6): pages opt in via refresh(),
    // focusSearch() and escape()
    Shortcut
    {
        sequence: "Ctrl+1"
        onActivated: root.openPage(0)
    }

    Shortcut
    {
        sequence: "Ctrl+2"
        onActivated: root.openPage(1)
    }

    Shortcut
    {
        sequence: "Ctrl+3"
        onActivated: root.openPage(2)
    }

    Shortcut
    {
        sequence: "Ctrl+4"
        onActivated: root.openPage(3)
    }

    Shortcut
    {
        sequence: "Ctrl+5"
        onActivated: root.openPage(4)
    }

    Shortcut
    {
        sequence: "Ctrl+R"
        onActivated: if (root.currentPage.refresh) root.currentPage.refresh()
    }

    Shortcut
    {
        sequence: "Ctrl+F"
        onActivated: if (root.currentPage.focusSearch) root.currentPage.focusSearch()
    }

    Connections
    {
        target: desktopSidebar

        function onItemSelected(index)
        {
            root.openPage(index)
        }
    }

    // Global feedback layer (docs/UX.md §3.2): bridge the backend error
    // and success signals so outcomes are visible from any page
    Snackbar
    {
        id: _snackbar

        // The shortcut an error carries: the core's own log, in the Data
        // page's Logs tab (docs/UX.md §3.2)
        onActioned:
        {
            root.initialDataTab = 1
            root.openPage(3)
        }
    }

    function notify(message)
    {
        _snackbar.actionText = ""
        _snackbar.show(message)
    }

    function notifyError(message)
    {
        _snackbar.actionText = i18n("View logs")
        _snackbar.showError(message)
    }

    // Stopping the core is confirmed first (docs/UX.md §3.3): the Home
    // page's button, the status chip's menu and the tray menu all come
    // through here, so there is one dialog and one wording for it
    function requestStopCore()
    {
        if (Klash.KlashCore.coreRunning && !_stopCoreDialog.visible)
            _stopCoreDialog.open()
    }

    ConfirmDialog
    {
        id: _stopCoreDialog

        // Named for the snapshot harness (KLASH_SNAPSHOT_CALL)
        objectName: "stopCoreDialog"

        title: i18n("Stop the core?")
        text: Klash.KlashCore.systemProxyActive
              ? i18n("Connections going through the core are cut until it is started again. The system proxy is turned off as well.")
              : i18n("Connections going through the core are cut until it is started again.")
        actionText: i18n("Stop")

        onConfirmed: Klash.KlashCore.stopCore()
    }

    Connections
    {
        target: Klash.KlashCore

        function onCoreStartFailed(reason)
        {
            root.notifyError(reason)
        }

        function onCoreStopFailed(reason)
        {
            root.notifyError(reason)
        }

        function onMixedPortFallback(requested, actual)
        {
            root.notifyError(i18n("Port %1 is in use, the proxy listens on %2 instead").arg(requested).arg(actual))
        }
    }

    Connections
    {
        target: Klash.Profiles

        function onProfileError(message)
        {
            root.notifyError(message)
        }

        function onProfileImported(id)
        {
            root.notify(i18n("Profile imported"))
        }

        function onProfileActivated(id)
        {
            const entry = Klash.Profiles.profiles.find(p => p.id === id)
            root.notify(entry ? i18n("Switched to %1").arg(entry.name)
                              : i18n("Profile switched"))
        }
    }
}
