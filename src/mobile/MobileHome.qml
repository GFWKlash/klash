/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Controls.impl

import org.maui.klash 1.0 as Klash

Pane
{
    id: control

    leftPadding: 20
    rightPadding: 20
    topPadding: 8

    readonly property bool vpnMode: Klash.Vpn.supported
    readonly property bool running: Klash.KlashCore.coreRunning
    readonly property bool busy: Klash.KlashCore.coreStarting || Klash.Vpn.busy

    // Empty when no profile is active: the core then runs the built-in
    // config, which sends everything direct
    readonly property string activeProfileName:
    {
        const entry = Klash.Profiles.profiles.find(p => p.id === Klash.Profiles.activeProfile)
        return entry ? entry.name : ""
    }
    readonly property bool hasProfile: activeProfileName.length > 0

    function toggleConnection()
    {
        if (control.vpnMode)
            Klash.Vpn.toggle()
        else if (control.running)
            Klash.KlashCore.stopCore()
        else
            Klash.KlashCore.startCore()
    }

    Flickable
    {
        anchors.fill: parent
        contentHeight: _content.implicitHeight
        clip: true

    ColumnLayout
    {
        id: _content

        width: parent.width
        spacing: 16

        // ---- Connection: the one primary action of the app ----
        ColumnLayout
        {
            Layout.fillWidth: true
            spacing: 6

            RowLayout
            {
                spacing: 8

                Rectangle
                {
                    width: 10
                    height: 10
                    radius: 5
                    color: control.running ? Klash.KlashTheme.successColor
                         : (control.busy ? Klash.KlashTheme.warningColor
                                         : Klash.KlashTheme.unknownColor)
                }

                Label
                {
                    font.weight: Font.Bold
                    font.pointSize: 15
                    text: control.busy ? (Klash.Vpn.state === Klash.Vpn.Disconnecting
                                          || (Klash.KlashCore.coreStarting && control.running)
                                          ? qsTr("Disconnecting…") : qsTr("Connecting…"))
                        : control.running ? qsTr("Connected") : qsTr("Not connected")
                }
            }

            Label
            {
                Layout.fillWidth: true
                opacity: 0.65
                wrapMode: Text.Wrap
                text: !control.running
                      ? (control.vpnMode ? qsTr("Routes the traffic of every app through the proxy.")
                                         : qsTr("Starts a local proxy other apps can use."))
                      : !control.hasProfile
                        ? qsTr("No profile: all traffic goes direct.")
                      : Klash.KlashCore.tunActive
                        ? qsTr("All traffic goes through %1").arg(control.activeProfileName)
                        : qsTr("Local proxy at 127.0.0.1:%1 · %2").arg(Klash.KlashCore.mixedPort)
                                                                  .arg(control.activeProfileName)
            }

            Button
            {
                Layout.fillWidth: true
                Layout.topMargin: 4
                Layout.preferredHeight: 52
                highlighted: !control.running
                enabled: !control.busy
                font.pointSize: 13
                font.weight: Font.DemiBold
                text: control.running ? qsTr("Disconnect") : qsTr("Connect")
                onClicked: control.toggleConnection()
            }
        }

        // ---- Mode ----
        ColumnLayout
        {
            Layout.fillWidth: true
            spacing: 6

            Label { font.weight: Font.Bold; text: qsTr("Mode") }
            ModeSelector { Layout.fillWidth: true }
        }

        // ---- Traffic ----
        RowLayout
        {
            Layout.fillWidth: true
            visible: control.running
            spacing: 12

            Repeater
            {
                model: [ { label: qsTr("Upload"), arrow: "↑", rate: Klash.KlashCore.realtimeUp,
                           total: Klash.KlashCore.totalUp },
                         { label: qsTr("Download"), arrow: "↓", rate: Klash.KlashCore.realtimeDown,
                           total: Klash.KlashCore.totalDown } ]

                ColumnLayout
                {
                    required property var modelData

                    Layout.fillWidth: true
                    spacing: 2
                    Label { opacity: 0.6; text: modelData.arrow + " " + modelData.label }
                    Label { font.pointSize: 13; font.weight: Font.Bold
                            text: Klash.KlashTheme.formatBytes(modelData.rate) + "/s" }
                    Label { opacity: 0.6; font.pointSize: 9
                            text: qsTr("total %1").arg(Klash.KlashTheme.formatBytes(modelData.total)) }
                }
            }
        }

        // ---- Quick proxies: active group selection ----
        Label
        {
            visible: _groupsModel.count > 0
            font.weight: Font.Bold
            text: qsTr("Proxy groups")
        }

        Repeater
        {
            model: Klash.ProxiesModel { id: _groupsModel; groupsOnly: true }

            delegate: ItemDelegate
            {
                required property var model

                Layout.fillWidth: true
                Layout.preferredHeight: 56
                leftPadding: 0
                rightPadding: 0

                contentItem: RowLayout
                {
                    spacing: 12

                    ColumnLayout
                    {
                        Layout.fillWidth: true
                        spacing: 2
                        Label { text: model.name; font.weight: Font.DemiBold }
                        Label
                        {
                            Layout.fillWidth: true
                            opacity: 0.65
                            font.pointSize: 10
                            elide: Text.ElideRight
                            text: model.now + "  ·  " + qsTr("%n node(s)", "", model.groupCount)
                        }
                    }

                    // Disclosure affordance: the row opens the node list
                    IconImage
                    {
                        source: "qrc:/org/maui/klash/mobile/icons/chevron.svg"
                        sourceSize: Qt.size(18, 18)
                        color: palette.windowText
                        opacity: 0.45
                    }
                }

                onClicked: _membersSheet.open(model.name)
            }
        }

        Label
        {
            visible: control.hasProfile && !control.running && _groupsModel.count === 0
            Layout.fillWidth: true
            opacity: 0.6
            wrapMode: Text.Wrap
            text: qsTr("Connect to pick nodes for the groups of %1.").arg(control.activeProfileName)
        }

        // First run: nothing to route through yet
        EmptyState
        {
            Layout.fillWidth: true
            Layout.topMargin: 16
            visible: !control.hasProfile
            title: qsTr("No profile yet")
            description: qsTr("Import a subscription to route traffic through your proxies. "
                              + "Without one, connecting sends everything direct.")

            Button
            {
                highlighted: true
                text: qsTr("Import a profile")
                onClicked: root.showTab(2)
            }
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
                            text: model.delay > 0 ? model.delay + " ms"
                                : (model.delay < 0 ? qsTr("timeout") : "—")
                        }
                    }
                }

                onClicked:
                {
                    if (!Klash.KlashCore.selectProxy(_membersSheet.groupName, model.name))
                        root.notifyError(qsTr("Failed to select %1").arg(model.name))
                }
            }
        }
    }
}
