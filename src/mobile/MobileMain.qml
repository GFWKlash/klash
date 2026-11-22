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

    // Mobile navigation: bottom tabs (thumb reach), no hover-dependent UI
    footer: TabBar
    {
        id: _tabBar

        Repeater
        {
            model: [
                { label: qsTr("Home"), icon: "home" },
                { label: qsTr("Proxies"), icon: "network" },
                { label: qsTr("Profiles"), icon: "description" },
                { label: qsTr("Logs"), icon: "text_snippet" }
            ]

            TabButton
            {
                required property var modelData
                width: implicitWidth
                text: modelData.label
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
        MobileLogs {}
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
