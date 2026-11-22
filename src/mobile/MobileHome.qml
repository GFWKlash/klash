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
                    color: Klash.KlashCore.coreRunning ? Klash.KlashTheme.successColor
                         : (Klash.KlashCore.coreStarting ? Klash.KlashTheme.warningColor
                                                         : Klash.KlashTheme.errorColor)
                }

            Label
            {
                font.weight: Font.Bold
                font.pointSize: 13.5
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
                Label { font.pointSize: 12.75; font.weight: Font.Bold
                        text: Klash.KlashTheme.formatBytes(Klash.KlashCore.realtimeUp) + "/s" }
                Label { opacity: 0.6; font.pointSize: 9
                        text: qsTr("total %1").arg(Klash.KlashTheme.formatBytes(Klash.KlashCore.totalUp)) }
            }

            ColumnLayout
            {
                Layout.fillWidth: true
                spacing: 2
                Label { opacity: 0.6; text: qsTr("↓ Download") }
                Label { font.pointSize: 12.75; font.weight: Font.Bold
                        text: Klash.KlashTheme.formatBytes(Klash.KlashCore.realtimeDown) + "/s" }
                Label { opacity: 0.6; font.pointSize: 9
                        text: qsTr("total %1").arg(Klash.KlashTheme.formatBytes(Klash.KlashCore.totalDown)) }
            }
        }

        // ---- Mode ----
        RowLayout
        {
            Layout.fillWidth: true

            Label { font.weight: Font.Bold; text: qsTr("Mode") }
            Item { Layout.fillWidth: true }

            // Single-choice semantics (docs/UX.md §4.1): exactly one mode active
            ButtonGroup { id: _modeGroup }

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
                    ButtonGroup.group: _modeGroup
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
                            color: checked ? Klash.KlashTheme.interactiveColor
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
                            font.pointSize: 9
                            text: model.typeString + " · " + qsTr("now: %1").arg(model.now)
                        }
                    }

                    Label
                    {
                        font.pointSize: 9
                        color: Klash.KlashTheme.interactiveColor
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
                        Label { opacity: 0.6; font.pointSize: 9; text: model.typeString }
                    }

                    Rectangle
                    {
                        radius: 12
                        width: 80
                        height: 26
                        color: Klash.KlashTheme.delayColor(model.delay)

                        Label
                        {
                            anchors.centerIn: parent
                            color: "white"
                            font.pointSize: 9
                            font.weight: Font.Bold
                            text: (model.delay > 0 && model.delay < 0xFFFF) ? model.delay + " ms"
                                : (model.delay === 0 ? qsTr("timeout") : "—")
                        }
                    }
                }

                onClicked:
                {
                    if (!Klash.KlashCore.selectProxy(_membersSheet.groupName, model.name))
                        root.notifyError(qsTr("Failed to select %1").arg(model.name))
                    _membersModel.refresh()
                }
            }
        }
    }
}
