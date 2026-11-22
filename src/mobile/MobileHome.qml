/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import org.maui.klash 1.0 as Klash

Pane
{
    id: control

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

    function delayColor(delay)
    {
        if (delay <= 0 || delay >= 0xFFFF)
            return "#9e9e9e"
        if (delay < 200)
            return "#4caf50"
        if (delay < 500)
            return "#ff9800"
        return "#f44336"
    }

    ColumnLayout
    {
        width: parent.width
        spacing: 12

        // ---- Status card ----
        ColumnLayout
        {
            Layout.fillWidth: true
            spacing: 4

            RowLayout
            {
                spacing: 8

                Rectangle
                {
                    width: 12
                    height: 12
                    radius: 6
                    color: Klash.KlashCore.coreRunning ? "#4caf50"
                         : (Klash.KlashCore.coreStarting ? "#ff9800" : "#f44336")
                }

                Label
                {
                    font.weight: Font.Bold
                    font.pixelSize: 18
                    text: Klash.KlashCore.coreRunning ? qsTr("Core is running")
                        : (Klash.KlashCore.coreStarting ? qsTr("Starting core...") : qsTr("Core is stopped"))
                }
            }

            Label
            {
                opacity: 0.6
                text: Klash.KlashCore.coreRunning
                      ? Klash.KlashCore.coreVersion + " · " + Klash.KlashCore.externalController
                        + " · " + qsTr("mixed port %1").arg(Klash.KlashCore.mixedPort)
                      : Klash.KlashCore.coreVersion
            }

            Button
            {
                enabled: !Klash.KlashCore.coreStarting
                text: Klash.KlashCore.coreRunning ? qsTr("Stop core") : qsTr("Start core")
                onClicked: Klash.KlashCore.coreRunning ? Klash.KlashCore.stopCore()
                                                       : Klash.KlashCore.startCore()
            }
        }

        // ---- Traffic ----
        RowLayout
        {
            Layout.fillWidth: true
            spacing: 12

            ColumnLayout
            {
                Layout.fillWidth: true
                spacing: 2
                Label { opacity: 0.6; text: qsTr("↑ Upload") }
                Label { font.pixelSize: 17; font.weight: Font.Bold
                        text: control.formatBytes(Klash.KlashCore.realtimeUp) + "/s" }
                Label { opacity: 0.6; font.pixelSize: 12
                        text: qsTr("total %1").arg(control.formatBytes(Klash.KlashCore.totalUp)) }
            }

            ColumnLayout
            {
                Layout.fillWidth: true
                spacing: 2
                Label { opacity: 0.6; text: qsTr("↓ Download") }
                Label { font.pixelSize: 17; font.weight: Font.Bold
                        text: control.formatBytes(Klash.KlashCore.realtimeDown) + "/s" }
                Label { opacity: 0.6; font.pixelSize: 12
                        text: qsTr("total %1").arg(control.formatBytes(Klash.KlashCore.totalDown)) }
            }
        }

        // ---- Mode ----
        RowLayout
        {
            Layout.fillWidth: true

            Label { font.weight: Font.Bold; text: qsTr("Mode") }
            Item { Layout.fillWidth: true }

            Repeater
            {
                // mihomo mode enum: Global=0, Rule=1, Direct=2
                model: [ { label: qsTr("Global"), value: 0 },
                         { label: qsTr("Rule"), value: 1 },
                         { label: qsTr("Direct"), value: 2 } ]

                delegate: AbstractButton
                {
                    required property var modelData

                    width: 72
                    height: 40
                    checkable: true
                    checked: Klash.KlashCore.mode === modelData.value

                    contentItem: Column
                    {
                        anchors.centerIn: parent
                        Label { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.label }
                        Rectangle
                        {
                            width: parent.width
                            height: 2
                            color: checked ? (Qt.styleHints.colorScheme === Qt.Dark ? "#64b5f6" : "#1d99f3")
                                           : "transparent"
                        }
                    }

                    onClicked: Klash.KlashCore.setMode(modelData.value)
                }
            }
        }

        Rectangle
        {
            Layout.fillWidth: true
            height: 1
            opacity: 0.15
        }

        // ---- Quick proxies: active group selection ----
        Label { font.weight: Font.Bold; text: qsTr("Proxies") }

        Connections
        {
            target: Klash.KlashCore
            function onCoreStarted() { _groupsModel.refresh() }
        }

        Repeater
        {
            model: Klash.ProxiesModel { id: _groupsModel; groupsOnly: true; Component.onCompleted: refresh() }

            delegate: ItemDelegate
            {
                required property var model

                width: control.width
                height: 56

                contentItem: RowLayout
                {
                    spacing: 12

                    ColumnLayout
                    {
                        Layout.fillWidth: true
                        spacing: 2
                        Label { text: model.name }
                        Label
                        {
                            opacity: 0.6
                            font.pixelSize: 12
                            text: model.typeString + " · " + qsTr("now: %1").arg(model.now)
                        }
                    }

                    Label
                    {
                        font.pixelSize: 12
                        color: Qt.styleHints.colorScheme === Qt.Dark ? "#64b5f6" : "#1d99f3"
                        text: qsTr("%1 nodes").arg(model.groupCount)
                    }
                }

                onClicked: _membersSheet.open(model.name)
            }
        }
    }

    // Bottom sheet with the members of the tapped group (mobile pattern)
    function openMembersSheet(group) { _membersSheet.open(group) }

    Popup
    {
        id: _membersSheet

        property string groupName: ""

        function open(group)
        {
            groupName = group
            _membersModel.group = group
            _membersModel.refresh()
            open()
        }

        anchors.centerIn: Overlay.overlay
        width: Math.min(control.width - 24, 420)
        height: Math.min(control.height - 48, 520)
        modal: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        ListView
        {
            anchors.fill: parent
            model: Klash.ProxyGroupModel { id: _membersModel }

            delegate: ItemDelegate
            {
                required property var model
                required property int index

                width: ListView.view.width
                height: 56
                highlighted: model.name === _membersModel.now

                contentItem: RowLayout
                {
                    spacing: 12

                    ColumnLayout
                    {
                        Layout.fillWidth: true
                        spacing: 2
                        Label { text: model.name + (model.supportUdp ? "  ·  UDP" : "") }
                        Label { opacity: 0.6; font.pixelSize: 12; text: model.typeString }
                    }

                    Rectangle
                    {
                        radius: 12
                        width: 80
                        height: 26
                        color: control.delayColor(model.delay)

                        Label
                        {
                            anchors.centerIn: parent
                            color: "white"
                            font.pixelSize: 12
                            font.weight: Font.Bold
                            text: (model.delay > 0 && model.delay < 0xFFFF) ? model.delay + " ms"
                                : (model.delay === 0 ? qsTr("timeout") : "—")
                        }
                    }
                }

                onClicked:
                {
                    Klash.KlashCore.selectProxy(_membersSheet.groupName, model.name)
                    _membersModel.refresh()
                }
            }
        }
    }
}
