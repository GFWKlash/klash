/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import org.mauikit.controls as Maui
import org.maui.klash 1.0 as Klash

Maui.Page
{
    id: control

    // Tab selected on creation (snapshot/test hook; -1 keeps the default)
    property int initialTab: -1
    onInitialTabChanged: if (initialTab >= 0) _tabBar.currentIndex = initialTab

    function formatBytes(bytes)
    {
        if (bytes < 1024)
            return bytes + " B"

        const units = ["KB", "MB", "GB", "TB"]
        let value = bytes / 1024
        let unit = 0

        while (value >= 1024 && unit < units.length - 1)
        {
            value /= 1024
            unit++
        }

        return (unit < 2 ? value.toFixed(1) : value.toFixed(2)) + " " + units[unit]
    }

    headBar.visible: !root.isWide

    headBar.leftContent: Maui.ToolButtonMenu
    {
        icon.name: "application-menu"

        MenuItem { text: i18n("Home"); icon.name: "home"; onTriggered: root.openPage(0) }
        MenuItem { text: i18n("Proxies"); icon.name: "network-server"; onTriggered: root.openPage(1) }
        MenuItem { text: i18n("Profiles"); icon.name: "document-import"; onTriggered: root.openPage(2) }
        MenuItem { text: i18n("Data"); icon.name: "dashboard-show"; onTriggered: root.openPage(3) }
        MenuItem { text: i18n("Settings"); icon.name: "settings-configure"; onTriggered: root.openPage(4) }
    }

    headBar.middleContent: RowLayout
    {
        Image
        {
            sourceSize.height: Maui.Style.iconSizes.medium
            sourceSize.width: Maui.Style.iconSizes.medium
            source: "qrc:/assets/logo.png"
        }

        Label
        {
            font.bold: true
            text: i18n("Data")
        }
    }

    headBar.rightContent: ToolButton
    {
        visible: _tabBar.currentIndex === 1 // logs
        icon.name: "edit-clear-all"
        text: i18n("Clear")
        onClicked: Klash.Logs.clear()
    }

    Klash.ConnectionsModel
    {
        id: _connectionsModel
        polling: _tabBar.currentIndex === 0
    }

    Klash.RulesModel
    {
        id: _rulesModel
        Component.onCompleted: refresh()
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
            Maui.ListBrowser
            {
                flickable.header: Column
                {
                    width: parent.width
                    topPadding: Maui.Style.space.medium

                    Label
                    {
                        x: Maui.Style.space.big
                        opacity: 0.7
                        text: i18n("%1 active connections").arg(_connectionsModel.count)
                    }
                }

                model: _connectionsModel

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
                            text: "↑ " + control.formatBytes(model.upload) + "\n↓ " + control.formatBytes(model.download)
                        }

                        ToolButton
                        {
                            icon.name: "dialog-close"
                            onClicked: _connectionsModel.closeConnection(model.id)
                        }
                    }
                }
            }

            // ---- Logs ----
            Item
            {
                ComboBox
                {
                    id: _logFilter
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.margins: Maui.Style.space.small
                    width: 140
                    model: ["All levels", "Debug", "Info", "Warning", "Error"]
                    currentIndex: Klash.Logs.levelFilter + 1
                    onActivated: Klash.Logs.levelFilter = currentIndex - 1
                }

                Maui.ListBrowser
                {
                    anchors.fill: parent
                    id: _logBrowser

                    model: Klash.Logs

                    delegate: Item
                    {
                        required property var model
                        required property int index

                        width: ListView.view.width
                        implicitHeight: _logRow.implicitHeight + 4

                        Label
                        {
                            id: _logRow
                            width: parent.width - Maui.Style.space.big * 2
                            x: Maui.Style.space.big
                            wrapMode: Text.WrapAnywhere
                            font.family: "Menlo"
                            font.pointSize: Maui.Style.defaultFontSize * 0.85
                            color: model.level === 3 ? "#f44336"
                                 : (model.level === 2 ? "#ff9800"
                                 : (model.level === 0 ? "#607d8b" : control.Maui.Theme.textColor))
                            text: model.time + "  " + model.message
                        }
                    }

                    ScrollBar.vertical: ScrollBar {}
                }
            }

            // ---- Rules ----
            Maui.ListBrowser
            {
                flickable.header: Column
                {
                    width: parent.width
                    topPadding: Maui.Style.space.medium

                    Label
                    {
                        x: Maui.Style.space.big
                        opacity: 0.7
                        text: i18n("%1 rules").arg(_rulesModel.count)
                    }
                }

                model: _rulesModel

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
