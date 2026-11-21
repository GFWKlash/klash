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

    // Show headbar when the sidebar is collapsed
    headBar.visible: !root.isWide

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
            text: i18n("Profiles")
            icon.name: "document-import"
            onTriggered: root.openPage(2)
        }

        MenuItem
        {
            text: i18n("Data")
            icon.name: "dashboard-show"
            onTriggered: root.openPage(3)
        }

        MenuItem
        {
            text: i18n("Settings")
            icon.name: "settings-configure"
            onTriggered: root.openPage(4)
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

    Flickable
    {
        anchors.fill: parent
        contentWidth: width
        contentHeight: _mainLayout.implicitHeight + Maui.Style.space.big * 2
        clip: true

        ScrollBar.vertical: ScrollBar {}

        ColumnLayout
        {
            id: _mainLayout
            width: Math.min(parent.width, Maui.Style.units.gridUnit * 45)
            anchors.horizontalCenter: parent.horizontalCenter
            y: Maui.Style.space.big
            spacing: Maui.Style.space.medium

            // ---- Core status card ----
            Rectangle
            {
                Layout.fillWidth: true
                implicitHeight: _coreRow.implicitHeight + Maui.Style.space.big * 2
                radius: Maui.Style.radiusV
                color: control.Maui.Theme.alternateBackgroundColor

                RowLayout
                {
                    id: _coreRow
                    anchors.fill: parent
                    anchors.margins: Maui.Style.space.big
                    spacing: Maui.Style.space.medium

                    Rectangle
                    {
                        id: _statusDot
                        Layout.preferredWidth: 14
                        Layout.preferredHeight: 14
                        radius: 7
                        color: Klash.KlashCore.coreRunning ? "#4caf50"
                             : (Klash.KlashCore.coreStarting ? "#ff9800" : "#f44336")
                    }

                    ColumnLayout
                    {
                        spacing: 2

                        Label
                        {
                            font.bold: true
                            text: Klash.KlashCore.coreRunning ? i18n("Core is running")
                                : (Klash.KlashCore.coreStarting ? i18n("Starting core...") : i18n("Core is stopped"))
                        }

                        Label
                        {
                            opacity: 0.7
                            text: Klash.KlashCore.coreRunning
                                  ? Klash.KlashCore.coreVersion + " · " + Klash.KlashCore.externalController
                                    + " · " + i18n("mixed port %1").arg(Klash.KlashCore.mixedPort)
                                  : Klash.KlashCore.coreVersion
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Button
                    {
                        enabled: !Klash.KlashCore.coreStarting
                        text: Klash.KlashCore.coreRunning ? i18n("Stop") : i18n("Start")
                        onClicked: Klash.KlashCore.coreRunning ? Klash.KlashCore.stopCore()
                                                               : Klash.KlashCore.startCore()
                    }
                }
            }

            // ---- Startup error banner ----
            Label
            {
                Layout.fillWidth: true
                visible: Klash.KlashCore.lastError.length > 0 && !Klash.KlashCore.coreRunning
                text: Klash.KlashCore.lastError
                color: "#f44336"
                wrapMode: Text.WrapAnywhere
            }

            // ---- Traffic cards ----
            RowLayout
            {
                Layout.fillWidth: true
                spacing: Maui.Style.space.medium

                Repeater
                {
                    model: [
                        { title: i18n("Upload"), arrow: "↑", up: true },
                        { title: i18n("Download"), arrow: "↓", up: false }
                    ]

                    Rectangle
                    {
                        required property var modelData

                        Layout.fillWidth: true
                        implicitHeight: _trafficCol.implicitHeight + Maui.Style.space.big * 2
                        radius: Maui.Style.radiusV
                        color: control.Maui.Theme.alternateBackgroundColor

                        ColumnLayout
                        {
                            id: _trafficCol
                            anchors.fill: parent
                            anchors.margins: Maui.Style.space.big
                            spacing: Maui.Style.space.tiny

                            Label
                            {
                                opacity: 0.7
                                text: modelData.arrow + " " + modelData.title
                            }

                            Label
                            {
                                font.pointSize: Maui.Style.defaultFontSize * 1.3
                                font.bold: true
                                text: formatBytes(modelData.up ? Klash.KlashCore.realtimeUp
                                                               : Klash.KlashCore.realtimeDown) + "/s"
                            }

                            Label
                            {
                                opacity: 0.7
                                text: i18n("total %1").arg(formatBytes(modelData.up ? Klash.KlashCore.totalUp
                                                                                    : Klash.KlashCore.totalDown))
                            }
                        }
                    }
                }
            }

            // ---- Mode card ----
            Rectangle
            {
                Layout.fillWidth: true
                implicitHeight: _modeRow.implicitHeight + Maui.Style.space.big * 2
                radius: Maui.Style.radiusV
                color: control.Maui.Theme.alternateBackgroundColor

                RowLayout
                {
                    id: _modeRow
                    anchors.fill: parent
                    anchors.margins: Maui.Style.space.big
                    spacing: Maui.Style.space.medium

                    Label
                    {
                        font.bold: true
                        text: i18n("Mode")
                    }

                    Item { Layout.fillWidth: true }

                    Repeater
                    {
                        // Mode enum follows mihomo: Global=0, Rule=1, Direct=2
                        model: [
                            { label: i18n("Global"), value: 0 },
                            { label: i18n("Rule"), value: 1 },
                            { label: i18n("Direct"), value: 2 }
                        ]

                        Button
                        {
                            required property var modelData

                            checkable: true
                            checked: Klash.KlashCore.mode === modelData.value
                            text: modelData.label
                            onClicked: Klash.KlashCore.setMode(modelData.value)
                        }
                    }
                }
            }
        }
    }
}
