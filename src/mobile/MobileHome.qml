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

    // mihomo mode enum: Global=0
    readonly property bool showGlobal: Klash.KlashCore.mode === 0
    readonly property int visibleGroups: Math.max(0, _groupsModel.count - (showGlobal ? 0 : 1))

    function nodeCount(n)
    {
        return n === 1 ? qsTr("1 node") : qsTr("%1 nodes").arg(n)
    }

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
                    readonly property bool stopping: Klash.Vpn.state === Klash.Vpn.Disconnecting
                                                     || (Klash.KlashCore.coreStarting && control.running)
                    // Without the system VPN only apps set to use the local
                    // proxy go through it: "Connected" would promise more
                    text: control.vpnMode
                          ? (control.busy ? (stopping ? qsTr("Disconnecting…") : qsTr("Connecting…"))
                             : control.running ? qsTr("Connected") : qsTr("Not connected"))
                          : (control.busy ? (stopping ? qsTr("Stopping…") : qsTr("Starting…"))
                             : control.running ? qsTr("Proxy running") : qsTr("Proxy off"))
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
                        ? (control.vpnMode ? qsTr("No profile: all traffic goes direct.")
                                           : qsTr("No profile: traffic goes direct. Proxy on 127.0.0.1:%1")
                                                 .arg(Klash.KlashCore.mixedPort))
                      // With the VPN the port is plumbing (it lives in
                      // Settings); as a plain proxy, apps must be pointed at it
                      : control.vpnMode
                        ? qsTr("Using %1").arg(control.activeProfileName)
                        : qsTr("Using %1 on 127.0.0.1:%2").arg(control.activeProfileName)
                                                          .arg(Klash.KlashCore.mixedPort)
            }

            // Filled to connect; tinted once connected, so the two states
            // cannot be mistaken for each other at a glance
            ActionButton
            {
                Layout.fillWidth: true
                Layout.topMargin: 4
                Layout.preferredHeight: 52
                tinted: control.running
                enabled: !control.busy
                text: control.vpnMode ? (control.running ? qsTr("Disconnect") : qsTr("Connect"))
                                      : (control.running ? qsTr("Stop proxy") : qsTr("Start proxy"))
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

        // ---- Traffic: the live rate is the number that matters ----
        Rectangle
        {
            Layout.fillWidth: true
            visible: control.running
            implicitHeight: _traffic.implicitHeight + 24
            radius: 10
            // Same fill as the ListRow cards (see ListRow.cardColor)
            color: Math.abs(palette.base.hslLightness - palette.window.hslLightness) > 0.04
                   ? palette.base
                   : palette.window.hslLightness < 0.5 ? Qt.lighter(palette.window, 1.5)
                                                       : Qt.darker(palette.window, 1.05)

            RowLayout
            {
                id: _traffic

                anchors.fill: parent
                anchors.margins: 12
                anchors.leftMargin: 16
                spacing: 12

                Repeater
                {
                    // Constant on purpose: the rate/total values are read in
                    // the delegates, so a new tick never rebuilds them
                    model: [ { label: qsTr("Upload"), arrow: "↑", up: true },
                             { label: qsTr("Download"), arrow: "↓", up: false } ]

                    ColumnLayout
                    {
                        required property var modelData

                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        spacing: 2
                        Label { opacity: 0.68; font.pointSize: 11
                                text: modelData.arrow + " " + modelData.label }
                        Label { font.pointSize: 17; font.weight: Font.DemiBold
                                text: Klash.KlashTheme.formatBytes(modelData.up ? Klash.KlashCore.realtimeUp
                                                                                : Klash.KlashCore.realtimeDown) + "/s" }
                        Label { opacity: 0.68; font.pointSize: 11
                                text: qsTr("%1 total").arg(Klash.KlashTheme.formatBytes(modelData.up ? Klash.KlashCore.totalUp
                                                                                                     : Klash.KlashCore.totalDown)) }
                    }
                }
            }
        }

        // ---- Quick proxies: active group selection ----
        // GLOBAL only routes traffic in Global mode; listed otherwise it
        // invites picking a node that has no effect. The core lists it last.
        Label
        {
            visible: control.visibleGroups > 0
            Layout.topMargin: 4
            font.weight: Font.Bold
            text: qsTr("Proxy groups")
        }

        ColumnLayout
        {
            Layout.fillWidth: true
            visible: control.visibleGroups > 0
            spacing: 0

        Repeater
        {
            model: Klash.ProxiesModel { id: _groupsModel; groupsOnly: true }

            delegate: ListRow
            {
                required property var model
                required property int index

                readonly property bool isGlobal: model.name === "GLOBAL"

                Layout.fillWidth: true
                visible: !isGlobal || control.showGlobal
                first: index === 0
                last: index === control.visibleGroups - 1
                title: model.name
                titleBold: true
                subtitle: model.now + "  ·  " + control.nodeCount(model.groupCount)
                showChevron: true

                onClicked: _membersSheet.openFor(model.name)
            }
        }
        }

        Label
        {
            visible: control.hasProfile && !control.running && _groupsModel.count === 0
            Layout.fillWidth: true
            opacity: 0.68
            wrapMode: Text.Wrap
            text: (control.vpnMode ? qsTr("Connect to pick nodes for the groups of %1.")
                                   : qsTr("Start the proxy to pick nodes for the groups of %1."))
                  .arg(control.activeProfileName)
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

            ActionButton
            {
                text: qsTr("Import a profile")
                onClicked: root.showTab(2)
            }
        }
    }
    }

    // Sheet with the nodes of the tapped group
    Popup
    {
        id: _membersSheet

        property string groupName: ""

        // Not named open(group): that shadowed Popup.open(), so the call
        // inside recursed forever and the sheet never appeared
        function openFor(group)
        {
            groupName = group
            _membersModel.group = group
            open()
        }

        // A bottom sheet, the phone convention on both platforms: a
        // centered dialog ran edge to edge and floated mid-screen
        parent: Overlay.overlay
        readonly property real _bottomInset: control.Window.window ? control.Window.window.SafeArea.margins.bottom : 0
        x: (parent.width - width) / 2
        y: parent.height - height
        width: Math.min(parent.width, 600)
        height: Math.min(_sheetColumn.implicitHeight + topPadding + bottomPadding,
                         parent.height * 0.85)
        modal: true
        padding: 16
        topPadding: 20
        bottomPadding: 16 + _bottomInset
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        enter: Transition
        {
            NumberAnimation { property: "y"; from: control.Window.height; duration: Klash.KlashTheme.reducedMotion ? 0 : 220; easing.type: Easing.OutCubic }
        }
        exit: Transition
        {
            NumberAnimation { property: "y"; to: control.Window.height; duration: Klash.KlashTheme.reducedMotion ? 0 : 180; easing.type: Easing.InCubic }
        }

        // Rounded on top only: the bottom runs off the screen edge
        background: Rectangle
        {
            color: palette.window
            radius: 14

            Rectangle
            {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: parent.radius
                color: parent.color
            }

            // Grabber: says the sheet can be dismissed
            Rectangle
            {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 6
                width: 36
                height: 5
                radius: 2.5
                color: palette.windowText
                opacity: 0.2
            }
        }

        ColumnLayout
        {
            id: _sheetColumn

            anchors.fill: parent
            spacing: 12

            Label
            {
                Layout.fillWidth: true
                font.pointSize: 17
                font.weight: Font.Bold
                elide: Text.ElideRight
                text: _membersSheet.groupName
            }

            ListView
            {
                Layout.fillWidth: true
                Layout.fillHeight: true
                implicitHeight: contentHeight
                clip: true
                model: Klash.ProxyGroupModel { id: _membersModel }

                delegate: NodeRow
                {
                    required property var model
                    required property int index

                    width: ListView.view.width
                    first: index === 0
                    last: index === ListView.view.count - 1
                    title: model.name
                    typeString: model.typeString
                    supportUdp: model.supportUdp
                    delay: model.delay
                    selected: model.name === _membersModel.now

                    onClicked:
                    {
                        if (!Klash.KlashCore.selectProxy(_membersSheet.groupName, model.name))
                            root.notifyError(qsTr("Failed to select %1").arg(model.name))
                    }
                }
            }
        }
    }
}
