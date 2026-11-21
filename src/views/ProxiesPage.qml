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

    // When empty the group list is shown, otherwise the members of the
    // selected group
    property string currentGroup: ""

    headBar.visible: !root.isWide

    headBar.leftContent: ToolButton
    {
        visible: control.currentGroup.length > 0
        icon.name: "go-previous"
        onClicked: control.currentGroup = ""
    }

    headBar.middleContent: Label
    {
        visible: control.currentGroup.length > 0
        font.bold: true
        text: control.currentGroup
    }

    headBar.rightContent: Button
    {
        visible: control.currentGroup.length > 0
        enabled: !Klash.KlashCore.coreStarting
        text: i18n("Test delay")
        onClicked: Klash.KlashCore.testGroup(control.currentGroup)
    }

    function delayColor(delay)
    {
        // 0xFFFF (65535) is the core's "unknown" sentinel
        if (delay <= 0 || delay >= 0xFFFF)
            return "#9e9e9e" // unknown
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

        function onCoreStarted()
        {
            _groupsModel.refresh()
        }

        function onGroupTested(group)
        {
            if (group === control.currentGroup)
            {
                _membersModel.refresh()
            }
            _groupsModel.refresh()
        }

        function onProxiesChanged()
        {
            _groupsModel.refresh()
            _membersModel.refresh()
        }
    }

    // ---- Group list ----
    Maui.ListBrowser
    {
        anchors.fill: parent
        visible: control.currentGroup.length === 0

        flickable.header: Column
        {
            width: parent.width
            topPadding: Maui.Style.space.medium

            Label
            {
                x: Maui.Style.space.big
                opacity: 0.7
                text: i18n("%1 proxy groups").arg(_groupsModel.count)
            }
        }

        model: _groupsModel

        delegate: Maui.ListBrowserDelegate
        {
            required property var model
            required property int index

            width: ListView.view.width

            label1.text: model.name
            label2.text: model.typeString
                         + (model.groupCount > 0 ? " · " + i18n("%1 nodes").arg(model.groupCount) : "")
                         + (model.now.length > 0 ? " · " + i18n("now: %1").arg(model.now) : "")

            onClicked:
            {
                control.currentGroup = model.name
            }
        }
    }

    // ---- Group members ----
    Maui.ListBrowser
    {
        anchors.fill: parent
        visible: control.currentGroup.length > 0

        model: _membersModel

        delegate: Maui.ListBrowserDelegate
        {
            id: _memberDelegate

            required property var model
            required property int index

            width: ListView.view.width

            isCurrentItem: model.name === _membersModel.now

            label1.text: model.name
                         + (model.supportUdp ? "  ·  UDP" : "")
            label2.text: model.typeString
            label3.text: (model.delay > 0 && model.delay < 0xFFFF) ? model.delay + " ms"
                        : (model.delay === 0 ? i18n("timeout") : "—")
            label3.color: control.delayColor(model.delay)
            label3.font.bold: true

            onClicked:
            {
                Klash.KlashCore.selectProxy(control.currentGroup, model.name)
            }
        }
    }
}
