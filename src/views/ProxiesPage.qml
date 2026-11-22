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
import "../components"

Maui.Page
{
    id: control

    // Snapshot contract: drilling into a group is driven through this
    // property (openPage(1, group)); on wide windows the master-detail
    // layout keeps both panes visible instead
    property string currentGroup: ""

    // Keyboard hooks (docs/UX.md §3.6), driven by the main window shortcuts
    function refresh()
    {
        _groupsModel.refresh()
        _membersModel.refresh()
    }

    function focusSearch()
    {
        if (control.currentGroup.length > 0)
            _searchField.forceActiveFocus()
    }

    Keys.onEscapePressed: if (control.currentGroup.length > 0) control.currentGroup = ""


    headBar.leftContent: ToolButton
    {
        visible: !root.isWide && control.currentGroup.length > 0
        icon.name: "go-previous"
        onClicked: control.currentGroup = ""
    }

    headBar.middleContent: Label
    {
        visible: control.currentGroup.length > 0
        font.bold: true
        text: control.currentGroup
    }

    headBar.rightContent: StatusChip {}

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

    // Search + delay sort over the group members (docs/UX.md §3.5, §4.2)
    Klash.SortFilterProxyModel
    {
        id: _membersProxy

        sourceModel: _membersModel
        filterRoleNames: ["name"]
        filterString: _searchField.text
        sortRoleName: _sortOrder.currentIndex === 1 ? "delay" : ""
        unknownDelaySinksLast: true
    }

    // ---- Streaming group delay test (docs/UX.md §3.4) ----
    // Fire single-node tests with a bounded in-flight window instead of the
    // blocking whole-group call, so badges fill in as results arrive.
    property var _testQueue: []
    property int _testTotal: 0
    property int _testDone: 0
    property int _inFlight: 0
    property bool _refreshScheduled: false

    readonly property bool testing: _testQueue.length > 0

    function startGroupTest()
    {
        if (control.testing || control.currentGroup.length === 0)
            return

        _testQueue = _membersModel.memberNames()
        _testTotal = _testQueue.length
        _testDone = 0
        _pump()
    }

    function _pump()
    {
        while (_inFlight < 5 && _testQueue.length > 0)
        {
            const name = _testQueue.shift()
            _inFlight++
            Klash.KlashCore.testProxy(name)
        }
    }

    function _scheduleRefresh()
    {
        // Throttle full model resets to one per frame
        if (_refreshScheduled)
            return
        _refreshScheduled = true
        Qt.callLater(function () {
            _refreshScheduled = false
            _membersModel.refresh()
            _groupsModel.refresh()
        })
    }

    Connections
    {
        target: Klash.KlashCore

        function onCoreStarted()
        {
            _groupsModel.refresh()
            _membersModel.refresh()
        }

        function onProxiesChanged()
        {
            _groupsModel.refresh()
            _membersModel.refresh()
        }

        // Legacy hook: the mobile pages still use the blocking group test
        function onGroupTested(group)
        {
            _groupsModel.refresh()
            if (group === control.currentGroup)
                _membersModel.refresh()
        }

        function onProxyTested(name)
        {
            _inFlight--
            _testDone++
            _scheduleRefresh()
            _pump()

            if (control._testQueue.length === 0 && control._inFlight === 0)
            {
                root.notify(i18n("Delay test finished for %1").arg(control.currentGroup))
            }
        }
    }

    Item
    {
        anchors.fill: parent

        // ---- Groups (master) ----
        Item
        {
            id: _groupsPane

            width: root.isWide ? Math.min(parent.width * 0.35, 340) : parent.width
            height: parent.height

            // Empty states (docs/UX.md §3.1): stopped core with a start
            // shortcut, or a running core whose profile defines no groups
            EmptyState
            {
                anchors.centerIn: parent
                visible: control.currentGroup.length === 0 && _groupsModel.count === 0
                title: Klash.KlashCore.coreRunning ? i18n("No proxy groups")
                                                   : i18n("Core is not running")
                description: Klash.KlashCore.coreRunning
                             ? i18n("The active profile does not define any proxy groups.")
                             : i18n("Start the core to load the proxies of the active profile.")
                Button
                {
                    visible: !Klash.KlashCore.coreRunning
                    text: i18n("Start core")
                    onClicked: Klash.KlashCore.startCore()
                }
            }

            Maui.ListBrowser
            {
                anchors.fill: parent
                visible: _groupsModel.count > 0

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
                    isCurrentItem: root.isWide && model.name === control.currentGroup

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
        }

        // Pane divider (wide windows only)
        Rectangle
        {
            visible: root.isWide && _groupsModel.count > 0
            x: _groupsPane.width
            width: 1
            height: parent.height
            color: control.Maui.Theme.alternateBackgroundColor
        }

        // ---- Members (detail) ----
        Item
        {
            x: root.isWide && _groupsModel.count > 0 ? _groupsPane.width + 1 : 0
            width: parent.width - (root.isWide && _groupsModel.count > 0 ? _groupsPane.width + 1 : 0)
            height: parent.height
            visible: root.isWide || control.currentGroup.length > 0

            ColumnLayout
            {
                anchors.fill: parent
                spacing: 0

                // Member pane toolbar: shared by the wide master-detail
                // layout and the narrow drill-in
                RowLayout
                {
                    Layout.fillWidth: true
                    visible: control.currentGroup.length > 0
                    spacing: Maui.Style.space.small

                    ToolButton
                    {
                        visible: !root.isWide
                        icon.name: "go-previous"
                        onClicked: control.currentGroup = ""
                    }

                    Label
                    {
                        font.bold: true
                        elide: Text.ElideMiddle
                        Layout.maximumWidth: 160
                        text: control.currentGroup
                    }

                    Item { Layout.fillWidth: true }

                    Maui.SearchField
                    {
                        id: _searchField
                        Layout.fillWidth: true
                        Layout.maximumWidth: 220
                        placeholderText: i18n("Filter nodes")
                        onAccepted: _searchField.text = _searchField.text.trim()
                    }

                    ComboBox
                    {
                        id: _sortOrder
                        model: [i18n("Default order"), i18n("By delay")]
                    }

                    Button
                    {
                        enabled: !control.testing && Klash.KlashCore.coreRunning
                        text: control.testing
                              ? i18n("Testing %1/%2").arg(control._testDone).arg(control._testTotal)
                              : i18n("Test delay")
                        onClicked: control.startGroupTest()
                    }
                }

                // No group selected on wide windows
                EmptyState
                {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: control.currentGroup.length === 0
                    title: i18n("Select a proxy group")
                    description: i18n("Pick a group on the left to browse and test its nodes.")
                }

                // Group with no members
                EmptyState
                {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: control.currentGroup.length > 0 && _membersModel.count === 0
                    title: i18n("No nodes in this group")
                    description: i18n("The group %1 does not contain any node.").arg(control.currentGroup)
                }

                Maui.ListBrowser
                {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: control.currentGroup.length > 0 && _membersModel.count > 0

                    model: _membersProxy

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
                        label3.color: Klash.KlashTheme.delayColor(model.delay)
                        label3.font.bold: true

                        onClicked:
                        {
                            if (!Klash.KlashCore.selectProxy(control.currentGroup, model.name))
                                root.notifyError(i18n("Failed to select %1").arg(model.name))
                        }
                    }
                }
            }
        }
    }
}
