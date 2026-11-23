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

    Klash.ConnectionsModel
    {
        id: _connModel
        polling: _dataTabBar.currentIndex === 0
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
                        opacity: 0.6
                        text: qsTr("%n active connection(s)", "", _connProxy.count)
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

                        delegate: ItemDelegate
                        {
                            id: _connDelegate

                            required property var model
                            required property int index

                            width: ListView.view.width

                            leftPadding: 0

                            rightPadding: 0
                            height: 64

                            contentItem: RowLayout
                            {
                                spacing: 8

                                ColumnLayout
                                {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    Label { text: _connDelegate.model.host + "  ·  " + _connDelegate.model.network.toUpperCase() }
                                    Label
                                    {
                                        opacity: 0.6
                                        font.pointSize: 9
                                        elide: Text.ElideMiddle
                                        Layout.fillWidth: true
                                        text: _connDelegate.model.chains
                                              + (_connDelegate.model.rule.length > 0 ? "  ·  " + _connDelegate.model.rule : "")
                                    }
                                }

                                Label
                                {
                                    opacity: 0.6
                                    font.pointSize: 9
                                    horizontalAlignment: Text.AlignRight
                                    text: "↑ " + Klash.KlashTheme.formatBytes(_connDelegate.model.upload)
                                          + "\n↓ " + Klash.KlashTheme.formatBytes(_connDelegate.model.download)
                                }

                                ToolButton
                                {
                                    // Icon-only: the label would squeeze the
                                    // host column (theme icons do not exist
                                    // on mobile, so a glyph stands in)
                                    Layout.preferredWidth: 48
                                    Layout.preferredHeight: 48
                                    text: "×"
                                    font.pointSize: 16
                                    Accessible.name: qsTr("Close connection")
                                    ToolTip.visible: hovered
                                    ToolTip.text: qsTr("Close connection")
                                    onClicked:
                                    {
                                        _connModel.closeConnection(_connDelegate.model.id)
                                        root.notify(qsTr("Connection closed"))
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

                property bool followTail: true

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

                        Button
                        {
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
                            required property var model
                            required property int index

                            width: _logView.width - 16
                            x: 8
                            topPadding: 2
                            wrapMode: Text.WrapAnywhere
                            font.family: Klash.KlashTheme.systemFixedFontFamily
                            font.pointSize: 8.25
                            color: model.level === 3 ? Klash.KlashTheme.errorColor
                                 : (model.level === 2 ? Klash.KlashTheme.warningColor
                                 : (model.level === 0 ? Klash.KlashTheme.unknownColor : palette.windowText))
                            text: model.time + "  " + model.message
                        }
                    }
                }

                Button
                {
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottomMargin: 12
                    visible: !_logsTab.followTail && Klash.Logs.count > 0
                    text: qsTr("Jump to end")
                    onClicked:
                    {
                        _logView.contentY = Math.max(0, _logView.contentHeight - _logView.height)
                        _logsTab.followTail = true
                    }
                }

                Connections
                {
                    target: Klash.Logs

                    function onCountChanged()
                    {
                        if (_logsTab.followTail && Klash.Logs.count > 0)
                        {
                            _logView.contentY = Math.max(0, _logView.contentHeight - _logView.height)
                        }
                    }
                }

                Connections
                {
                    target: _logView

                    function onAtYEndChanged()
                    {
                        _logsTab.followTail = _logView.atYEnd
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
                        opacity: 0.6
                        text: qsTr("%n rule(s)", "", _rulesProxy.count)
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

                        delegate: ItemDelegate
                        {
                            id: _ruleDelegate

                            required property var model
                            required property int index

                            width: ListView.view.width

                            leftPadding: 0

                            rightPadding: 0
                            height: 56

                            contentItem: ColumnLayout
                            {
                                spacing: 2

                                Label { text: _ruleDelegate.model.payload.length > 0 ? _ruleDelegate.model.payload : "—" }
                                Label
                                {
                                    opacity: 0.6
                                    font.pointSize: 9
                                    text: _ruleDelegate.model.type + "  →  " + _ruleDelegate.model.proxy
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
