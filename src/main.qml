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

import "views"

Maui.ApplicationWindow
{
    id: root
    title: "Klash"

    function openPage(index, group)
    {
        // 0 = Home, 1 = Proxies, 2 = Profiles, 3 = Data, 4 = Settings
        switch (index)
        {
        case 1:
            _stackView.replace(_proxiesPageComp)
            if (group !== undefined && group.length > 0)
                _stackView.currentItem.currentGroup = group
            break
        case 2:
            _stackView.replace(_profilesPageComp)
            break
        case 3:
            _stackView.replace(_dataPageComp)
            break
        case 4:
            _stackView.replace(_settingsPageComp)
            break
        default:
            _stackView.replace(_homePageComp)
            break
        }
    }

    Component
    {
        id: _homePageComp

        HomePage
        {
            Maui.Controls.showCSD: true

            headBar.leftContent: Maui.ToolButtonMenu
            {
                icon.name: "application-menu"

                MenuItem
                {
                    text: i18n("Home")
                    icon.name: "home"
                    onTriggered: root.openPage(0)
                }

                MenuItem
                {
                    text: i18n("Proxies")
                    icon.name: "network-server"
                    onTriggered: root.openPage(1)
                }

                MenuItem
                {
                    text: i18n("Data")
                    icon.name: "dashboard-show"
                    onTriggered: root.openPage(2)
                }

                MenuItem
                {
                    text: i18n("Settings")
                    icon.name: "settings-configure"
                    onTriggered: root.openPage(3)
                }
            }

            headBar.middleContent: RowLayout
            {
                spacing: 2
                Layout.maximumWidth: 500
                Layout.minimumWidth: 0

                Image
                {
                    sourceSize.height: Maui.Style.iconSizes.big
                    sourceSize.width: Maui.Style.iconSizes.big
                    source: "qrc:/assets/logo.png"
                }

                Label
                {
                    font.bold: true
                    text: i18n("Klash")
                }
            }
        }
    }

    Component
    {
        id: _proxiesPageComp

        ProxiesPage
        {
            Maui.Controls.showCSD: true
        }
    }

    Component
    {
        id: _profilesPageComp

        ProfilesPage
        {
            Maui.Controls.showCSD: true
        }
    }

    // TODO(M6): connections, logs and rules views
    Component
    {
        id: _dataPageComp

        Maui.Page
        {
            Maui.Controls.showCSD: true
            headBar.visible: !root.isWide

            Label
            {
                anchors.centerIn: parent
                opacity: 0.6
                text: i18n("Connections, logs and rules will arrive in a later milestone")
            }
        }
    }

    // TODO(M4): settings page
    Component
    {
        id: _settingsPageComp

        Maui.Page
        {
            Maui.Controls.showCSD: true
            headBar.visible: !root.isWide

            Label
            {
                anchors.centerIn: parent
                opacity: 0.6
                text: i18n("Settings will arrive in a later milestone")
            }
        }
    }

    Maui.SideBarView
    {
        id: _sideBarView
        anchors.fill: parent

        sideBar.preferredWidth: Kirigami.Units.gridUnit
            * (Maui.Handy.isWindows ? 15 : 13)

        sideBarContent: DesktopSidebar
        {
            id: desktopSidebar
        }

        StackView
        {
            id: _stackView
            anchors.fill: parent
            initialItem: _homePageComp
        }
    }

    Connections
    {
        target: desktopSidebar

        function onItemSelected(index)
        {
            root.openPage(index)
        }
    }
}
