/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import org.maui.klash 1.0 as Klash

// Data page (docs/UX.md §4.4): connections, logs and rules, closing the
// gap with the desktop app (audit A4).
Pane
{
    id: control

    leftPadding: 20
    rightPadding: 20
    topPadding: 4

    // The StackLayout keeps every tab alive: poll only while this page is
    // the one on screen, and not while the app sits in the background
    readonly property bool onScreen: StackLayout.isCurrentItem
                                     && Qt.application.state === Qt.ApplicationActive

    Klash.ConnectionsModel
    {
        id: _connModel
        polling: control.onScreen && _dataTabBar.currentIndex === 0
    }

    // The log model ticks even while nothing changes, so it polls only
    // while its own segment is the visible one
    Binding
    {
        target: Klash.Logs
        property: "polling"
        value: control.onScreen && _dataTabBar.currentIndex === 1
    }

    // Named for MobileMain, which lands the error banner's "View logs"
    // action here
    function showLogs()
    {
        _dataTabBar.currentIndex = 1
    }

    Klash.RulesModel
    {
        id: _rulesSource
        Component.onCompleted: refresh()
    }

    Connections
    {
        target: Klash.KlashCore

        function onCoreStarted()
        {
            _rulesSource.refresh()
        }
    }

    ColumnLayout
    {
        anchors.fill: parent
        spacing: 0

        SegmentedControl
        {
            id: _dataTabBar
            Layout.fillWidth: true
            Layout.bottomMargin: 4
            model: [qsTr("Connections"), qsTr("Logs"), qsTr("Rules")]
            currentIndex: 0
            onActivated: (index) => currentIndex = index
        }

        StackLayout
        {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: _dataTabBar.currentIndex

            // ---- Connections ----
            Item
            {
                ColumnLayout
                {
                    anchors.fill: parent
                    spacing: 0

                    TextField
                    {
                        id: _connSearch
                        Layout.fillWidth: true
                        Layout.topMargin: 8
                        Layout.bottomMargin: 8
                        placeholderText: qsTr("Search host, rule, chain")
                    }

                    Klash.SortFilterProxyModel
                    {
                        id: _connProxy

                        sourceModel: _connModel
                        filterRoleNames: ["host", "rule", "chains"]
                        filterString: _connSearch.text
                    }

                    Label
                    {
                        Layout.fillWidth: true
                        visible: _connProxy.count > 0
                        opacity: 0.68
                        text: _connProxy.count === 1 ? qsTr("1 active connection")
                              : qsTr("%1 active connections").arg(_connProxy.count)
                    }

                    EmptyState
                    {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: _connProxy.count === 0
                        title: _connSearch.text.length > 0 ? qsTr("No matching connections")
                                                           : qsTr("No active connections")
                        description: _connSearch.text.length > 0
                                     ? qsTr("Nothing matches %1.").arg(_connSearch.text)
                                     : qsTr("Connections routed through the core show up here in real time.")
                    }

                    ListView
                    {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: _connProxy.count > 0
                        clip: true
                        model: _connProxy

                        delegate: ListRow
                        {
                            id: _connDelegate

                            required property var model
                            required property int index

                            width: ListView.view.width
                            first: index === 0
                            last: index === ListView.view.count - 1
                            rightPadding: 4
                            title: model.host
                            subtitle: model.network.toUpperCase() + "  ·  " + model.chains
                                      + (model.rule.length > 0 ? "  ·  " + model.rule : "")

                            Label
                            {
                                anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                                opacity: 0.68
                                font.pointSize: 11
                                horizontalAlignment: Text.AlignRight
                                text: "↑ " + Klash.KlashTheme.formatBytes(_connDelegate.model.upload)
                                      + "\n↓ " + Klash.KlashTheme.formatBytes(_connDelegate.model.download)
                            }

                            ToolButton
                            {
                                // Icon-only: the label would squeeze the host
                                // (theme icons do not exist on mobile, so a
                                // glyph stands in)
                                width: 44
                                height: 44
                                text: "×"
                                font.pointSize: 17
                                opacity: 0.5
                                Accessible.name: qsTr("Close connection")
                                onClicked:
                                {
                                    if (_connModel.closeConnection(_connDelegate.model.id))
                                        root.notify(qsTr("Connection closed"))
                                    else
                                        root.notifyError(qsTr("Failed to close the connection"))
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

                property bool followTail: true

                function pinToTail()
                {
                    // The list's own way to its end: rows dropped at the top
                    // move the content's origin, so contentHeight alone does
                    // not tell where the end is
                    _logView.positionViewAtEnd()
                }

                ColumnLayout
                {
                    anchors.fill: parent
                    spacing: 0

                    RowLayout
                    {
                        Layout.fillWidth: true
                        Layout.topMargin: 8
                        Layout.bottomMargin: 8

                        ComboBox
                        {
                            id: _logFilter
                            model: [qsTr("All levels"), qsTr("Debug"), qsTr("Info"), qsTr("Warning"), qsTr("Error")]
                            currentIndex: Klash.Logs.levelFilter + 1
                            onActivated: Klash.Logs.levelFilter = currentIndex - 1
                        }

                        Item { Layout.fillWidth: true }

                        // A plain text action: clearing the view is secondary
                        ToolButton
                        {
                            palette.buttonText: control.palette.accent
                            font.pointSize: 13
                            text: qsTr("Clear")
                            enabled: Klash.Logs.count > 0
                            onClicked:
                            {
                                Klash.Logs.clear()
                                root.notify(qsTr("Log cleared"))
                            }
                        }
                    }

                    EmptyState
                    {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: Klash.Logs.count === 0
                        title: qsTr("No log entries")
                        description: qsTr("Core messages appear here as they arrive; use the level filter to narrow them down.")
                    }

                    ListView
                    {
                        id: _logView
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: Klash.Logs.count > 0
                        clip: true
                        model: Klash.Logs

                        delegate: Label
                        {
                            id: _logLine

                            required property var model
                            required property int index

                            // Level name next to the color: color never
                            // carries the state alone (docs/UX.md §7)
                            readonly property string levelName: model.level === 3 ? qsTr("error")
                                                              : model.level === 2 ? qsTr("warning")
                                                              : model.level === 0 ? qsTr("debug") : ""

                            width: _logView.width - 16
                            x: 8
                            topPadding: 2
                            wrapMode: Text.WrapAnywhere
                            font.family: Klash.KlashTheme.systemFixedFontFamily
                            font.pointSize: 8.25
                            color: model.level === 3 ? Klash.KlashTheme.errorColor
                                 : (model.level === 2 ? Klash.KlashTheme.warningColor
                                 : (model.level === 0 ? Klash.KlashTheme.unknownColor : palette.windowText))
                            text: (levelName.length > 0 ? levelName + "  " : "")
                                  + model.time + "  " + model.message
                        }
                    }
                }

                // Floating pill over the log, the same family as the other
                // call-to-action buttons
                ActionButton
                {
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottomMargin: 12
                    implicitHeight: 36
                    font.pointSize: 12
                    visible: !_logsTab.followTail && Klash.Logs.count > 0
                    text: qsTr("Jump to end")
                    onClicked:
                    {
                        _logsTab.pinToTail()
                        _logsTab.followTail = true
                    }
                }

                Connections
                {
                    target: Klash.Logs

                    function onCountChanged()
                    {
                        if (_logsTab.followTail && Klash.Logs.count > 0)
                            _logsTab.pinToTail()
                    }
                }

                Connections
                {
                    target: _logView

                    // Only the user moving the view stops the follow; new
                    // entries grow the content and leave the view short of
                    // the end for a moment
                    function onMovementStarted()
                    {
                        _logsTab.followTail = false
                    }

                    function onMovementEnded()
                    {
                        _logsTab.followTail = _logView.atYEnd
                    }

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

                    TextField
                    {
                        id: _rulesSearch
                        Layout.fillWidth: true
                        Layout.topMargin: 8
                        Layout.bottomMargin: 8
                        placeholderText: qsTr("Search payload, type")
                    }

                    Klash.SortFilterProxyModel
                    {
                        id: _rulesProxy

                        sourceModel: _rulesSource
                        filterRoleNames: ["payload", "type"]
                        filterString: _rulesSearch.text
                    }

                    Label
                    {
                        Layout.fillWidth: true
                        visible: _rulesProxy.count > 0
                        opacity: 0.68
                        text: _rulesProxy.count === 1 ? qsTr("1 rule") : qsTr("%1 rules").arg(_rulesProxy.count)
                    }

                    EmptyState
                    {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: _rulesProxy.count === 0
                        title: _rulesSearch.text.length > 0 ? qsTr("No matching rules")
                                                            : qsTr("No rules")
                        description: _rulesSearch.text.length > 0
                                     ? qsTr("Nothing matches %1.").arg(_rulesSearch.text)
                                     : qsTr("The routing rules of the active profile show up here.")
                    }

                    ListView
                    {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: _rulesProxy.count > 0
                        clip: true
                        model: _rulesProxy

                        delegate: ListRow
                        {
                            required property var model
                            required property int index

                            width: ListView.view.width
                            first: index === 0
                            last: index === ListView.view.count - 1
                            // MATCH has no payload: it is the catch-all
                            title: model.payload.length > 0 ? model.payload : qsTr("Everything else")
                            subtitle: model.type + "  →  " + model.proxy
                        }
                    }
                }
            }
        }
    }
}
