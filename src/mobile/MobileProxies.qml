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

    // Full proxy browser with drill-in
    property string currentGroup: ""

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

        RowLayout
        {
            Layout.fillWidth: true
            visible: control.currentGroup.length > 0
            spacing: 4

            Button
            {
                flat: true
                text: qsTr("Groups")
                onClicked: control.currentGroup = ""
            }

            Label
            {
                Layout.fillWidth: true
                font.weight: Font.Bold
                text: control.currentGroup
            }

            Button
            {
                flat: true
                text: qsTr("Test delay")
                onClicked: Klash.KlashCore.testGroup(control.currentGroup)
            }
        }

        // ---- Group list ----
        ListView
        {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: control.currentGroup.length === 0
            model: _groupsModel

            header: Label
            {
                x: 16
                topPadding: 12
                bottomPadding: 8
                opacity: 0.6
                text: qsTr("%1 proxy groups").arg(_groupsModel.count)
            }

            delegate: ItemDelegate
            {
                required property var model
                required property int index

                width: ListView.view ? ListView.view.width : 0
                height: 60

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
                            text: model.typeString
                                  + (model.groupCount > 0 ? " · " + qsTr("%1 nodes").arg(model.groupCount) : "")
                                  + (model.now.length > 0 ? " · " + qsTr("now: %1").arg(model.now) : "")
                        }
                    }
                }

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

            header: Label
            {
                x: 16
                topPadding: 12
                bottomPadding: 8
                opacity: 0.6
                text: qsTr("now: %1").arg(_membersModel.now)
            }

            delegate: ItemDelegate
            {
                required property var model
                required property int index

                width: ListView.view ? ListView.view.width : 0
                height: 60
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
                        radius: 14
                        width: 92
                        height: 28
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

                onClicked: Klash.KlashCore.selectProxy(control.currentGroup, model.name)
            }
        }
    }
}
