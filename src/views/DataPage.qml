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
import "../components"

Maui.Page
{
    id: control

    // Tab selected on creation (snapshot/test hook; -1 keeps the default)
    property int initialTab: -1
    onInitialTabChanged: if (initialTab >= 0) _tabBar.currentIndex = initialTab

    // Keyboard hooks (docs/UX.md §3.6), driven by the main window shortcuts
    function refresh()
    {
        _rulesModel.refresh()
        _connectionsModel.refresh()
    }

    function focusSearch()
    {
        // The Logs tab has no search field: its filter is the level
        // dropdown, and focusing an invisible field would eat keystrokes
        if (_tabBar.currentIndex === 0)
            _connSearch.forceActiveFocus()
        else if (_tabBar.currentIndex === 2)
            _rulesSearch.forceActiveFocus()
    }


    headBar.leftContent: NarrowNavMenu {}

    headBar.middleContent: PageTitle
    {
        text: i18n("Data")
    }

    // Icon only where the labels would not fit next to the title and the
    // status chip
    headBar.rightContent: [
        ToolButton
        {
            visible: _tabBar.currentIndex === 1 // logs
            icon.name: "edit-copy"
            text: i18n("Copy all")
            display: control.width < Kirigami.Units.gridUnit * 24 ? AbstractButton.IconOnly : AbstractButton.TextBesideIcon
            ToolTip.visible: hovered
            ToolTip.delay: Maui.Style.units.toolTipDelay
            ToolTip.text: text
            enabled: Klash.Logs.count > 0
            onClicked:
            {
                if (Klash.Logs.copyAll())
                    root.notify(i18n("Log copied to the clipboard"))
            }
        },

        ToolButton
        {
            visible: _tabBar.currentIndex === 1 // logs
            icon.name: "edit-clear-all"
            text: i18n("Clear")
            display: control.width < Kirigami.Units.gridUnit * 24 ? AbstractButton.IconOnly : AbstractButton.TextBesideIcon
            ToolTip.visible: hovered
            ToolTip.delay: Maui.Style.units.toolTipDelay
            ToolTip.text: text
            enabled: Klash.Logs.count > 0
            onClicked:
            {
                Klash.Logs.clear()
                root.notify(i18n("Log cleared"))
            }
        },

        StatusChip {}
    ]

    Klash.ConnectionsModel
    {
        id: _connectionsModel
        // Only while this page and the connections tab are on screen
        polling: Klash.Nav.currentPageIndex === 3 && _tabBar.currentIndex === 0
    }

    // The log model ticks even while nothing changes, so it polls only
    // while its own tab is the visible one
    Binding
    {
        target: Klash.Logs
        property: "polling"
        value: Klash.Nav.currentPageIndex === 3 && _tabBar.currentIndex === 1
    }

    // Search over connections (docs/UX.md §3.5): host, rule and chain text
    Klash.SortFilterProxyModel
    {
        id: _connProxy

        sourceModel: _connectionsModel
        filterRoleNames: ["host", "rule", "chains"]
        filterString: _connSearch.text
    }

    Klash.RulesModel
    {
        id: _rulesModel
        Component.onCompleted: refresh()
    }

    // Search over rules: payload and type
    Klash.SortFilterProxyModel
    {
        id: _rulesProxy

        sourceModel: _rulesModel
        filterRoleNames: ["payload", "type"]
        filterString: _rulesSearch.text
    }

    Connections
    {
        target: Klash.KlashCore

        function onCoreStarted()
        {
            _rulesModel.refresh()
        }
    }

    ColumnLayout
    {
        anchors.fill: parent
        spacing: 0

        TabBar
        {
            id: _tabBar
            Layout.fillWidth: true

            TabButton { text: i18n("Connections") }
            TabButton { text: i18n("Logs") }
            TabButton { text: i18n("Rules") }
        }

        StackLayout
        {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: _tabBar.currentIndex

            // ---- Connections ----
            Item
            {
                ColumnLayout
                {
                    anchors.fill: parent
                    spacing: 0

                    RowLayout
                    {
                        Layout.fillWidth: true
                        Layout.leftMargin: Maui.Style.space.big
                        Layout.topMargin: Maui.Style.space.medium
                        Layout.rightMargin: Maui.Style.space.big

                        Label
                        {
                            opacity: 0.7
                            text: i18np("%1 active connection", "%1 active connections", _connProxy.count)
                        }

                        Item { Layout.fillWidth: true }

                        Maui.SearchField
                        {
                            id: _connSearch
                            Layout.fillWidth: true
                            Layout.maximumWidth: 240
                            placeholderText: i18n("Search host, rule, chain")
                        }
                    }

                    EmptyState
                    {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: _connProxy.count === 0
                        title: _connSearch.text.length > 0 ? i18n("No matching connections")
                                                           : i18n("No active connections")
                        description: _connSearch.text.length > 0
                                     ? i18n("Nothing matches %1.", _connSearch.text)
                                     : i18n("Connections routed through the core show up here in real time.")
                    }

                    Maui.ListBrowser
                    {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: _connProxy.count > 0
                        // Rows scrolled out of the list must not be painted
                        // over the tab bar above it: the browser does not
                        // clip by default
                        clip: true

                        model: _connProxy

                        delegate: Item
                        {
                            required property var model
                            required property int index

                            width: ListView.view.width
                            implicitHeight: _connRow.implicitHeight + Maui.Style.space.medium

                            Rectangle
                            {
                                anchors.fill: parent
                                color: index % 2 === 0 ? "transparent" : control.Maui.Theme.alternateBackgroundColor
                            }

                            RowLayout
                            {
                                id: _connRow
                                anchors.fill: parent
                                anchors.margins: Maui.Style.space.small

                                ColumnLayout
                                {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    Label { text: model.host + "  ·  " + model.network.toUpperCase() }
                                    Label
                                    {
                                        opacity: 0.7
                                        elide: Text.ElideMiddle
                                        Layout.fillWidth: true
                                        text: model.chains + (model.rule.length > 0 ? "  ·  " + model.rule : "")
                                    }
                                }

                                Label
                                {
                                    opacity: 0.7
                                    horizontalAlignment: Text.AlignRight
                                    text: "↑ " + Klash.KlashTheme.formatBytes(model.upload) + "\n↓ " + Klash.KlashTheme.formatBytes(model.download)
                                }

                                ToolButton
                                {
                                    icon.name: "dialog-close"
                                    // Icon-only on screen, named for
                                    // assistive technology (docs/UX.md §4.4)
                                    text: i18n("Close connection")
                                    display: AbstractButton.IconOnly
                                    Accessible.name: text
                                    onClicked:
                                    {
                                        if (_connectionsModel.closeConnection(model.id))
                                            root.notify(i18n("Connection closed"))
                                        else
                                            root.notifyError(i18n("Failed to close the connection"))
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ---- Logs ----
            Item
            {
                id: _logsTab

                // Follow the tail unless the user scrolled away (docs/UX.md §4.4)
                property bool followTail: true

                function pinToTail()
                {
                    // The list's own way to its end: rows dropped at the top
                    // move the content's origin, so contentHeight alone does
                    // not tell where the end is
                    _logBrowser.flickable.positionViewAtEnd()
                }

                ColumnLayout
                {
                    anchors.fill: parent
                    spacing: 0

                    RowLayout
                    {
                        Layout.fillWidth: true
                        Layout.leftMargin: Maui.Style.space.big
                        Layout.topMargin: Maui.Style.space.medium
                        Layout.rightMargin: Maui.Style.space.big

                        ComboBox
                        {
                            id: _logFilter
                            model: [i18n("All levels"), i18n("Debug"), i18n("Info"), i18n("Warning"), i18n("Error")]
                            currentIndex: Klash.Logs.levelFilter + 1
                            onActivated: Klash.Logs.levelFilter = currentIndex - 1
                        }

                        Item { Layout.fillWidth: true }

                        Label
                        {
                            opacity: 0.7
                            text: i18np("%1 entry", "%1 entries", Klash.Logs.count)
                        }
                    }

                    EmptyState
                    {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: Klash.Logs.count === 0
                        title: i18n("No log entries")
                        description: i18n("Core messages appear here as they arrive; use the level filter to narrow them down.")
                    }

                    Maui.ListBrowser
                    {
                        id: _logBrowser
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: Klash.Logs.count > 0
                        clip: true

                        model: Klash.Logs

                        delegate: Item
                        {
                            id: _logDelegate

                            required property var model
                            required property int index

                            // Level name next to the color: color never
                            // carries the state alone (docs/UX.md §7)
                            readonly property string levelName: model.level === 3 ? i18n("error")
                                                              : model.level === 2 ? i18n("warning")
                                                              : model.level === 0 ? i18n("debug") : ""

                            width: ListView.view.width
                            implicitHeight: _logRow.implicitHeight + 4

                            RowLayout
                            {
                                id: _logRow
                                width: parent.width - Maui.Style.space.big * 2
                                x: Maui.Style.space.big
                                spacing: Maui.Style.space.small

                                Label
                                {
                                    visible: _logDelegate.levelName.length > 0
                                    text: _logDelegate.levelName
                                    font.pointSize: Maui.Style.defaultFontSize * 0.7
                                    font.bold: true
                                    color: _logDelegate.model.level === 3 ? Klash.KlashTheme.errorColor
                                         : (_logDelegate.model.level === 2 ? Klash.KlashTheme.warningColor
                                                                           : Klash.KlashTheme.unknownColor)
                                }

                                Label
                                {
                                    Layout.fillWidth: true
                                    wrapMode: Text.WrapAnywhere
                                    font.family: Klash.KlashTheme.systemFixedFontFamily
                                    font.pointSize: Maui.Style.defaultFontSize * 0.85
                                    color: _logDelegate.model.level === 3 ? Klash.KlashTheme.errorColor
                                         : (_logDelegate.model.level === 2 ? Klash.KlashTheme.warningColor
                                         : (_logDelegate.model.level === 0 ? Klash.KlashTheme.unknownColor
                                                                           : control.Maui.Theme.textColor))
                                    text: _logDelegate.model.time + "  " + _logDelegate.model.message
                                }
                            }
                        }
                    }
                }

                Button
                {
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottomMargin: Maui.Style.space.medium
                    visible: !_logsTab.followTail && Klash.Logs.count > 0
                    text: i18n("Jump to end")
                    onClicked:
                    {
                        _logsTab.pinToTail()
                        _logsTab.followTail = true
                    }
                }

                Connections
                {
                    target: Klash.Logs

                    // New entries: keep scrolling while the user follows the tail
                    function onCountChanged()
                    {
                        if (_logsTab.followTail && Klash.Logs.count > 0)
                            _logsTab.pinToTail()
                    }
                }

                Connections
                {
                    target: _logBrowser.flickable

                    // Only the user moving the view stops the follow. New
                    // entries grow the content and leave the view short of
                    // the end for a moment, so being at the end cannot be
                    // what decides it.
                    function onMovementStarted()
                    {
                        _logsTab.followTail = false
                    }

                    function onMovementEnded()
                    {
                        _logsTab.followTail = _logBrowser.flickable.atYEnd
                    }

                    // The rows are laid out after they are added, and the
                    // view is resized after the page is shown: pin again
                    // once either has happened
                    function onContentHeightChanged()
                    {
                        if (_logsTab.followTail)
                            _logsTab.pinToTail()
                    }

                    function onHeightChanged()
                    {
                        if (_logsTab.followTail)
                            _logsTab.pinToTail()
                    }
                }
            }

            // ---- Rules ----
            Item
            {
                ColumnLayout
                {
                    anchors.fill: parent
                    spacing: 0

                    RowLayout
                    {
                        Layout.fillWidth: true
                        Layout.leftMargin: Maui.Style.space.big
                        Layout.topMargin: Maui.Style.space.medium
                        Layout.rightMargin: Maui.Style.space.big

                        Label
                        {
                            opacity: 0.7
                            text: i18np("%1 rule", "%1 rules", _rulesProxy.count)
                        }

                        Item { Layout.fillWidth: true }

                        Maui.SearchField
                        {
                            id: _rulesSearch
                            Layout.fillWidth: true
                            Layout.maximumWidth: 240
                            placeholderText: i18n("Search payload, type")
                        }
                    }

                    EmptyState
                    {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: _rulesProxy.count === 0
                        title: _rulesSearch.text.length > 0 ? i18n("No matching rules")
                                                            : i18n("No rules")
                        description: _rulesSearch.text.length > 0
                                     ? i18n("Nothing matches %1.", _rulesSearch.text)
                                     : i18n("The routing rules of the active profile show up here.")
                    }

                    Maui.ListBrowser
                    {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: _rulesProxy.count > 0
                        clip: true

                        model: _rulesProxy

                        delegate: Maui.ListBrowserDelegate
                        {
                            required property var model
                            required property int index

                            width: ListView.view.width

                            label1.text: model.payload.length > 0 ? model.payload : "—"
                            label2.text: model.type + "  →  " + model.proxy
                        }
                    }
                }
            }
        }
    }
}
