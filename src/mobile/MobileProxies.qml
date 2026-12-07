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

    // Search over the member names (docs/UX.md §3.5)
    Klash.SortFilterProxyModel
    {
        id: _membersProxy

        sourceModel: _membersModel
        filterRoleNames: ["name"]
        filterString: _filterField.text
    }

    // The whole-group delay test runs as one core call; the button stays
    // on "Testing…" until its groupTested lands, so taps cannot stack it
    property string _testingGroup: ""

    Connections
    {
        target: Klash.KlashCore

        function onCoreStarted() { _groupsModel.refresh() }

        function onGroupTested(group)
        {
            if (group === control._testingGroup)
                control._testingGroup = ""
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
                enabled: control._testingGroup.length === 0
                text: control._testingGroup.length > 0 ? qsTr("Testing…") : qsTr("Test")
                Accessible.name: qsTr("Test the delay of every node")
                onClicked:
                {
                    if (control._testingGroup.length > 0)
                        return
                    control._testingGroup = control.currentGroup
                    Klash.KlashCore.testGroup(control.currentGroup)
                }
            }
        }

        // Filter for the members, above the list (docs/UX.md §3.5)
        TextField
        {
            id: _filterField
            Layout.fillWidth: true
            Layout.bottomMargin: 8
            visible: control.currentGroup.length > 0
            placeholderText: qsTr("Filter nodes")
            // No capitalised "Filter", no autocorrect on node names
            inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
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
        // Nothing matches the filter: say so instead of an empty list
        EmptyState
        {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: control.currentGroup.length > 0 && _membersProxy.count === 0
                     && _filterField.text.length > 0 && _membersModel.count > 0
            title: qsTr("No matching nodes")
            description: qsTr("Nothing matches %1.").arg(_filterField.text)
        }

        // A group with no members at all (a provider that failed to load,
        // or a profile that left it empty): say so instead of a blank page
        EmptyState
        {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: control.currentGroup.length > 0 && _membersModel.count === 0
            title: qsTr("No nodes")
            description: qsTr("%1 has no nodes. Update the profile, or check its proxy providers.")
                         .arg(control.currentGroup)
        }

        ListView
        {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: control.currentGroup.length > 0 && _membersProxy.count > 0
            model: _membersProxy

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
