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

    leftPadding: 20
    rightPadding: 20
    topPadding: 0

    // Full proxy browser with drill-in
    property string currentGroup: ""

    Klash.ProxiesModel
    {
        id: _groupsModel
        groupsOnly: true
        Component.onCompleted: refresh()
    }

    Klash.ProxyGroupModel
    {
        id: _membersModel
        group: control.currentGroup
    }

    Connections
    {
        target: Klash.KlashCore

        function onCoreStarted() { _groupsModel.refresh() }

        function onGroupTested(group)
        {
            if (group === control.currentGroup)
                _membersModel.refresh()
            _groupsModel.refresh()
        }

        function onProxiesChanged()
        {
            _groupsModel.refresh()
            _membersModel.refresh()
        }
    }

    ColumnLayout
    {
        anchors.fill: parent
        spacing: 0

        // Drill-in header: back to the groups, the group, its delay test
        RowLayout
        {
            Layout.fillWidth: true
            Layout.bottomMargin: 8
            visible: control.currentGroup.length > 0
            spacing: 4

            ToolButton
            {
                leftPadding: 0
                icon.source: "qrc:/org/maui/klash/mobile/icons/back.svg"
                icon.width: 18
                icon.height: 18
                icon.color: control.palette.accent
                spacing: 2
                display: AbstractButton.TextBesideIcon
                palette.buttonText: control.palette.accent
                font.pointSize: 13
                text: qsTr("Groups")
                Accessible.name: qsTr("Back to groups")
                onClicked: control.currentGroup = ""
            }

            Label
            {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                font.pointSize: 13
                font.weight: Font.DemiBold
                text: control.currentGroup
            }

            ToolButton
            {
                rightPadding: 0
                palette.buttonText: control.palette.accent
                font.pointSize: 13
                text: qsTr("Test")
                Accessible.name: qsTr("Test the delay of every node")
                onClicked: Klash.KlashCore.testGroup(control.currentGroup)
            }
        }

        // ---- Group list ----
        EmptyState
        {
            Layout.fillWidth: true
            Layout.topMargin: 32
            visible: control.currentGroup.length === 0 && _groupsModel.count === 0
            title: Klash.KlashCore.coreRunning ? qsTr("No proxy groups")
                                               : Klash.Vpn.supported ? qsTr("Not connected")
                                                                     : qsTr("Proxy off")
            description: Klash.KlashCore.coreRunning
                         ? qsTr("The active profile defines no proxy groups.")
                         : Klash.Vpn.supported ? qsTr("Connect to pick the nodes of each proxy group.")
                                               : qsTr("Start the proxy to pick the nodes of each proxy group.")

            ActionButton
            {
                visible: !Klash.KlashCore.coreRunning
                text: qsTr("Go to Home")
                onClicked: root.showTab(0)
            }
        }

        // Keeps the empty state at the top
        Item
        {
            Layout.fillHeight: true
            visible: control.currentGroup.length === 0 && _groupsModel.count === 0
        }

        ListView
        {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: control.currentGroup.length === 0 && _groupsModel.count > 0
            model: _groupsModel

            spacing: 0

            delegate: ListRow
            {
                required property var model
                required property int index

                width: ListView.view ? ListView.view.width : 0
                first: index === 0
                last: index === ListView.view.count - 1
                title: model.name
                titleBold: true
                subtitle: model.typeString
                          + (model.now.length > 0 ? "  ·  " + model.now : "")
                          + "  ·  " + (model.groupCount === 1 ? qsTr("1 node")
                                                              : qsTr("%1 nodes").arg(model.groupCount))
                showChevron: true

                onClicked: control.currentGroup = model.name
            }
        }

        // ---- Group members ----
        ListView
        {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: control.currentGroup.length > 0
            model: _membersModel

            // The check on the row says which node is in use
            delegate: NodeRow
            {
                required property var model
                required property int index

                width: ListView.view ? ListView.view.width : 0
                first: index === 0
                last: index === ListView.view.count - 1
                title: model.name
                typeString: model.typeString
                supportUdp: model.supportUdp
                delay: model.delay
                selected: model.name === _membersModel.now

                onClicked:
                {
                    if (!Klash.KlashCore.selectProxy(control.currentGroup, model.name))
                        root.notifyError(qsTr("Failed to select %1").arg(model.name))
                }
            }
        }
    }
}
