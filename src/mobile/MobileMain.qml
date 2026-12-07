/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import org.maui.klash 1.0 as Klash

ApplicationWindow
{
    id: root

    visible: true
    width: 390
    height: 844
    title: qsTr("Klash")
    // The pages are Panes: a Pane behind everything gives the area under
    // the status bar exactly their color, in every style and theme
    background: Pane { padding: 0 }

    // One accent for every control, the shared interactive token. It flips
    // with the theme: dark in the light theme, where white keeps its
    // contrast on it, light in the dark theme, where it carries dark ink.
    palette.accent: Klash.KlashTheme.interactiveColor

    // Snapshot/test hook: offscreen no color scheme is reported, so the dark
    // theme is switched on from the entry point
    property bool forceDarkTheme: false

    Component.onCompleted:
    {
        // The Material style keeps its accent in an attached property that
        // has no C++ API, and its module is not built for iOS. Where that
        // style runs, an object is created from source to point the accent
        // at the same token, on the window: controls inherit the style's
        // values from the window, not from its content item.
        if (Qt.platform.os === "ios")
            return

        Qt.createQmlObject('import QtQuick\n'
                           + 'import QtQuick.Controls.Material\n'
                           + 'import org.maui.klash 1.0 as Klash\n'
                           + 'QtObject {\n'
                           + '    Component.onCompleted: {\n'
                           + '        root.Material.accent = Qt.binding(function () { return Klash.KlashTheme.interactiveColor })\n'
                           + '        root.Material.theme = Qt.binding(function () { return root.forceDarkTheme ? Material.Dark : Material.System })\n'
                           + '    }\n'
                           + '}\n', root, "MaterialAccent")
    }

    // Tab to select on creation (snapshot/test hook; -1 keeps the default)
    property int initialTab: -1
    onInitialTabChanged: if (initialTab >= 0) _tabBar.currentIndex = initialTab

    // Large page title, the iOS/Material convention: says where you are.
    // A Pane so it has the page color and pads for the status bar itself
    header: Pane
    {
        topPadding: root.SafeArea.margins.top + 8
        bottomPadding: 4
        leftPadding: 20
        rightPadding: 20

        Label
        {
            width: parent.width
            elide: Text.ElideRight
            font.pointSize: 26
            font.weight: Font.Bold
            // Home carries the app name, the other pages their tab name
            text: _tabBar.currentIndex === 0 ? qsTr("Klash")
                : (_tabBar.currentItem ? _tabBar.currentItem.text : "")
        }
    }

    // Mobile navigation: bottom tabs (thumb reach), no hover-dependent UI.
    // The page set comes from the Nav registry so the mobile and desktop
    // apps always expose the same pages with the same names (docs/UX.md §2.4)
    footer: TabBar
    {
        id: _tabBar

        // Clear of the gesture bar / home indicator
        bottomPadding: root.SafeArea.margins.bottom
        // Native tab bars stay under the keyboard instead of riding on it
        visible: !Qt.inputMethod.visible
        // Feedback belongs to the page it came from
        onCurrentIndexChanged: _snackbar.dismiss()

        Repeater
        {
            model: Klash.Nav.pages

            TabButton
            {
                required property var model

                font.pointSize: 10
                leftPadding: 2
                rightPadding: 2
                display: AbstractButton.TextUnderIcon
                icon.source: "qrc:/org/maui/klash/mobile/icons/" + model.id + ".svg"
                icon.width: 22
                icon.height: 22
                text: qsTr(model.name)
            }
        }
    }

    // Abnormal states that deserve a persistent banner (docs/UX.md §2.5):
    // a failed start, and no profile to route through. Merely being
    // disconnected is the resting state of a VPN app and stays on Home.
    readonly property bool startFailed: Klash.KlashCore.startError.length > 0 && !Klash.KlashCore.coreRunning
    readonly property bool noProfile: !startFailed && Klash.Profiles.profiles.length === 0

    ColumnLayout
    {
        anchors.fill: parent
        spacing: 0

        // The banner: named state, one action that leads out of it
        Rectangle
        {
            id: _banner

            property bool failed: root.startFailed

            Layout.fillWidth: true
            visible: root.startFailed || root.noProfile
            implicitHeight: 44
            color: failed ? Qt.rgba(Klash.KlashTheme.errorColor.r, Klash.KlashTheme.errorColor.g,
                                    Klash.KlashTheme.errorColor.b, 0.14)
                          : Qt.rgba(Klash.KlashTheme.warningColor.r, Klash.KlashTheme.warningColor.g,
                                    Klash.KlashTheme.warningColor.b, 0.14)

            RowLayout
            {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 8
                spacing: 8

                // The color is repeated by the words next to it
                Rectangle
                {
                    width: 9
                    height: 9
                    radius: 4.5
                    color: _banner.failed ? Klash.KlashTheme.errorColor : Klash.KlashTheme.warningColor
                }

                Label
                {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    font.pointSize: 12
                    text: _banner.failed ? qsTr("The proxy failed to start")
                                         : qsTr("No profile: traffic goes direct")
                }

                ToolButton
                {
                    palette.buttonText: root.palette.accent
                    font.pointSize: 12
                    font.weight: Font.DemiBold
                    text: _banner.failed ? qsTr("View logs") : qsTr("Add a profile")
                    Accessible.name: text
                    onClicked:
                    {
                        if (_banner.failed)
                        {
                            root.showTab(3)
                            _dataPage.showLogs()
                        }
                        else
                        {
                            root.showTab(2)
                        }
                    }
                }
            }
        }

        StackLayout
        {
            Layout.fillWidth: true
            Layout.fillHeight: true
            // No safe-area margins here: the pages are Panes, and Controls pad
            // for the status bar and notch themselves since Qt 6.9
            currentIndex: _tabBar.currentIndex

            // The system back key (docs/UX.md §2.4): undo in-page depth
            // first, leave the app only from where nothing is open. Unhandled
            // key presses climb the parents, so the layout sees whatever its
            // pages (text fields aside, which swallow their own keys) let
            // through; popups close themselves on the same key before it
            // ever gets here.
            Keys.onPressed: (event) =>
            {
                if (event.key !== Qt.Key_Back && event.key !== Qt.Key_Escape)
                    return
                // The keyboard closes first, as the system does elsewhere
                if (Qt.inputMethod.visible)
                    return
                if (_tabBar.currentIndex === 1 && _proxiesPage.currentGroup.length > 0)
                {
                    _proxiesPage.currentGroup = ""
                    event.accepted = true
                }
            }

            MobileHome {}
            MobileProxies { id: _proxiesPage }
            MobileProfiles {}
            MobileData { id: _dataPage }
            MobileSettings {}
        }
    }

    // Global feedback layer (docs/UX.md §3.2): backend errors are visible
    // from every tab
    Snackbar
    {
        id: _snackbar
        // Over the whole window, so it lands on the page title (under the
        // status bar) rather than on the page's first controls
        parent: Overlay.overlay
        edge: Qt.TopEdge
        topInset: root.SafeArea.margins.top
        errorTimeout: 6000
    }

    function showTab(index)
    {
        _tabBar.currentIndex = index
    }

    function notify(message)
    {
        _snackbar.show(message)
    }

    function notifyError(message)
    {
        _snackbar.showError(message)
    }

    Connections
    {
        target: Klash.KlashCore

        function onCoreStartFailed(reason)
        {
            root.notifyError(reason)
        }

        // With the VPN, VpnController reports a failed stop itself (Vpn.error)
        function onCoreStopFailed(reason)
        {
            if (!Klash.Vpn.supported)
                root.notifyError(reason)
        }

        function onMixedPortFallback(requested, actual)
        {
            root.notifyError(qsTr("Port %1 is in use, the proxy listens on %2 instead").arg(requested).arg(actual))
        }
    }

    Connections
    {
        target: Klash.Vpn

        function onError(message)
        {
            root.notifyError(message)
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
            root.notify(qsTr("Profile imported"))
        }

        function onProfileActivated(id)
        {
            const entry = Klash.Profiles.profiles.find(p => p.id === id)
            root.notify(entry ? qsTr("Switched to %1").arg(entry.name)
                              : qsTr("Profile switched"))
        }
    }
}
