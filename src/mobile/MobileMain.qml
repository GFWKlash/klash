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
    color: Qt.styleHints.colorScheme === Qt.Dark ? "#121212" : "#f5f6f8"

    // Tab to select on creation (snapshot/test hook; -1 keeps the default)
    property int initialTab: -1
    onInitialTabChanged: if (initialTab >= 0) _tabBar.currentIndex = initialTab

    // Mobile navigation: bottom tabs (thumb reach), no hover-dependent UI.
    // The page set comes from the Nav registry so the mobile and desktop
    // apps always expose the same pages with the same names (docs/UX.md §2.4)
    footer: TabBar
    {
        id: _tabBar

        Repeater
        {
            model: Klash.Nav.pages

            TabButton
            {
                required property var model

                font.pointSize: 11
                leftPadding: 4
                rightPadding: 4
                text: qsTr(model.name)
            }
        }
    }

    StackLayout
    {
        anchors.fill: parent
        currentIndex: _tabBar.currentIndex

        MobileHome {}
        MobileProxies {}
        MobileProfiles {}
        MobileData {}
        MobileSettings {}
    }

    // Global feedback layer (docs/UX.md §3.2): backend errors are visible
    // from every tab
    Snackbar
    {
        id: _snackbar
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

        function onMixedPortFallback(requested, actual)
        {
            root.notifyError(qsTr("Port %1 is in use, the proxy listens on %2 instead").arg(requested).arg(actual))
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
