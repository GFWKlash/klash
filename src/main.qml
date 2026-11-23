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
    title: "Klash"

    // Tab to select when the Data page is opened (snapshot/test hook)
    property int initialDataTab: -1

    function openPage(index, group)
    {
        // 0 = Home, 1 = Proxies, 2 = Profiles, 3 = Data, 4 = Settings
        // (mirrors the Nav page registry)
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
            if (root.initialDataTab >= 0)
                _stackView.currentItem.initialTab = root.initialDataTab
            break
        case 4:
            _stackView.replace(_settingsPageComp)
            break
        default:
            _stackView.replace(_homePageComp)
            break
        }

        Klash.Nav.currentPageIndex = index
    }

    Component
    {
        id: _homePageComp

        HomePage
        {
            Maui.Controls.showCSD: true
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

    Component
    {
        id: _dataPageComp

        DataPage
        {
            Maui.Controls.showCSD: true
        }
    }

    Component
    {
        id: _settingsPageComp

        SettingsPage
        {
            Maui.Controls.showCSD: true
        }
    }

    Maui.SideBarView
    {
        id: _sideBarView
        anchors.fill: parent

        sideBar.preferredWidth: Kirigami.Units.gridUnit * 10

        sideBarContent: DesktopSidebar
        {
            id: desktopSidebar
        }

        StackView
        {
            id: _stackView
            anchors.fill: parent
            initialItem: _homePageComp

            // Page transitions (docs/UX.md §6.5): opacity only, gated on
            // the reduced-motion preference
            replaceEnter: Transition
            {
                NumberAnimation
                {
                    property: "opacity"
                    from: 0
                    to: 1
                    duration: Klash.KlashTheme.reducedMotion ? 0 : 200
                }
            }

            replaceExit: Transition
            {
                NumberAnimation
                {
                    property: "opacity"
                    from: 1
                    to: 0
                    duration: Klash.KlashTheme.reducedMotion ? 0 : 100
                }
            }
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
        onActivated: if (_stackView.currentItem.refresh) _stackView.currentItem.refresh()
    }

    Shortcut
    {
        sequence: "Ctrl+F"
        onActivated: if (_stackView.currentItem.focusSearch) _stackView.currentItem.focusSearch()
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
