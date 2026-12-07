/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.mauikit.controls as Maui
import org.maui.klash 1.0 as Klash
import "../components"

Maui.Page
{
    id: control

    // Snapshot contract: drilling into a group is driven through this
    // property (openPage(1, group)); where both panes fit, the
    // master-detail layout keeps them visible instead
    property string currentGroup: ""

    // Both panes side by side only when this page is wide enough for the
    // two of them. A wide window is not enough: with the sidebar open it
    // takes its share, and below this the member toolbar no longer fits.
    // Narrower pages drill into one group at a time instead.
    readonly property bool twoPanes: control.width >= Maui.Style.units.gridUnit * 46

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

    // With both panes shown the detail pane must not sit empty, and the
    // selected group must be one the core still lists. An empty list is a
    // core that is starting or reloading: the selection is then kept for
    // when the groups come back.
    function followGroups()
    {
        if (!control.twoPanes || _groupsModel.count === 0)
            return
        if (control.currentGroup.length === 0 || !_groupsModel.hasName(control.currentGroup))
            control.currentGroup = _groupsModel.nameAt(0)
    }

    onTwoPanesChanged: control.followGroups()

    Keys.onEscapePressed: if (control.currentGroup.length > 0) control.currentGroup = ""


    headBar.leftContent: [
        NarrowNavMenu
        {
        },
        ToolButton
        {
            // Drilled into a group on a narrow page: back to the groups
            visible: !control.twoPanes && control.currentGroup.length > 0
            icon.name: "go-previous"
            text: i18n("Back to the groups")
            display: AbstractButton.IconOnly
            Accessible.name: text
            ToolTip.visible: hovered
            ToolTip.delay: Maui.Style.units.toolTipDelay
            ToolTip.text: text
            onClicked: control.currentGroup = ""
        }
    ]

    headBar.middleContent: [
        // The page name yields to the group's where both do not fit next to
        // the back button and the status chip
        PageTitle
        {
            visible: control.currentGroup.length === 0 || control.twoPanes
                      || control.width >= Kirigami.Units.gridUnit * 26
            text: i18n("Proxies")
        },

        // Drilled into a group: name it, as the other pages name themselves
        Label
        {
            visible: !control.twoPanes && control.currentGroup.length > 0
            elide: Text.ElideMiddle
            Layout.maximumWidth: Maui.Style.units.gridUnit * 12
            text: control.currentGroup
        }
    ]

    headBar.rightContent: StatusChip {}

    Klash.ProxiesModel
    {
        id: _groupsModel
        groupsOnly: true
        Component.onCompleted: refresh()
    }

    Connections
    {
        target: _groupsModel

        function onRowsInserted() { control.followGroups() }
        function onRowsRemoved() { control.followGroups() }
        function onModelReset() { control.followGroups() }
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
    //
    // `_testing` is a plain bool set and cleared by hand, not a binding on
    // the queue: shifting names off a var array in place never notifies,
    // and a `testing: _testQueue.length > 0` binding held true for ever
    // after the first run, wedging the button.
    property var _testQueue: []
    property string _testGroup: ""
    property int _testTotal: 0
    property int _testDone: 0
    property int _inFlight: 0
    property bool _testing: false

    readonly property bool testing: _testing

    function startGroupTest()
    {
        if (control.testing || control.currentGroup.length === 0)
            return

        _testQueue = _membersModel.memberNames()
        _testGroup = control.currentGroup
        _testTotal = _testQueue.length
        _testDone = 0
        _testing = true
        _pump()
    }

    // Drops a run in progress: the queue goes, the results still in flight
    // land without counting towards anything
    function _abortGroupTest()
    {
        _testQueue = []
        _testGroup = ""
        _testTotal = 0
        _testDone = 0
        _testing = false
    }

    onCurrentGroupChanged: control._abortGroupTest()

    onVisibleChanged: if (visible) control.forceActiveFocus()

    function _pump()
    {
        while (_inFlight < 5 && _testQueue.length > 0)
        {
            const name = _testQueue.shift()
            _inFlight++
            Klash.KlashCore.testProxy(name)
        }
    }

    // The models follow KlashCore's snapshot on their own (both connect to
    // proxiesChanged), so results need no re-read of the whole proxy list;
    // only the accounting and the pump happen here.
    Connections
    {
        target: Klash.KlashCore

        function onCoreStopped()
        {
            control._abortGroupTest()
        }

        // Legacy hook: the mobile pages still use the blocking group test
        function onGroupTested(group)
        {
            if (group === control.currentGroup)
                _membersModel.refresh()
        }

        function onProxyTested(name)
        {
            // Never negative: a run aborted mid-flight leaves decrements
            // owed by results that were already in the air
            _inFlight = Math.max(0, _inFlight - 1)
            // Only a run in progress counts results; stragglers of an
            // aborted one land after it is gone
            if (control._testGroup.length > 0)
                _testDone++
            _pump()

            if (control._testGroup.length > 0 && control._testQueue.length === 0 && control._inFlight === 0)
            {
                root.notify(i18n("Delay test finished for %1").arg(control._testGroup))
                _testing = false
                _testGroup = ""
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

            // Hidden while drilled into a group, where the members take
            // its place
            visible: control.twoPanes || control.currentGroup.length === 0
            width: control.twoPanes ? Math.min(parent.width * 0.35, 340) : parent.width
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
                // Rows scrolled out of the list must not be painted over
                // what sits above it: the browser does not clip by default
                clip: true

                flickable.header: Column
                {
                    width: parent.width
                    topPadding: Maui.Style.space.medium

                    Label
                    {
                        x: Maui.Style.space.big
                        opacity: 0.7
                        text: i18np("%1 proxy group", "%1 proxy groups", _groupsModel.count)
                    }
                }

                model: _groupsModel

                delegate: Maui.ListBrowserDelegate
                {
                    required property var model
                    required property int index

                    width: ListView.view.width
                    isCurrentItem: control.twoPanes && model.name === control.currentGroup

                    label1.text: model.name
                    label2.text: model.typeString
                                 + (model.groupCount > 0 ? " · " + i18np("%1 node", "%1 nodes", model.groupCount) : "")
                                 + (model.now.length > 0 ? " · " + i18n("now: %1").arg(model.now) : "")

                    onClicked:
                    {
                        control.currentGroup = model.name
                    }
                }
            }
        }

        // Pane divider (with both panes shown)
        Rectangle
        {
            visible: control.twoPanes && _groupsModel.count > 0
            x: _groupsPane.width
            width: 1
            height: parent.height
            color: control.Maui.Theme.alternateBackgroundColor
        }

        // ---- Members (detail) ----
        Item
        {
            x: control.twoPanes && _groupsModel.count > 0 ? _groupsPane.width + 1 : 0
            width: parent.width - (control.twoPanes && _groupsModel.count > 0 ? _groupsPane.width + 1 : 0)
            height: parent.height
            visible: control.twoPanes || control.currentGroup.length > 0

            ColumnLayout
            {
                anchors.fill: parent
                spacing: 0

                // Member pane toolbar: shared by the wide master-detail
                // layout and the narrow drill-in. When drilled in, the head
                // bar carries the back button and the group's name
                RowLayout
                {
                    Layout.fillWidth: true
                    visible: control.currentGroup.length > 0
                    spacing: Maui.Style.space.small

                    Label
                    {
                        visible: control.twoPanes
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
                        // A floor, so that a narrow row cannot squeeze the
                        // field out of it
                        Layout.minimumWidth: Maui.Style.units.gridUnit * 7
                        placeholderText: i18n("Filter nodes")
                        onAccepted: _searchField.text = _searchField.text.trim()
                    }

                    ComboBox
                    {
                        id: _sortOrder
                        model: [i18n("Default order"), i18n("By delay")]
                        // Sized to its labels: the style would give it the
                        // width of a form field, which the row cannot spare
                        Layout.minimumWidth: Maui.Style.units.gridUnit * 9
                        Layout.maximumWidth: Maui.Style.units.gridUnit * 9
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
                    // Rows scrolled out of the list must not be painted
                    // over the toolbar above it
                    clip: true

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
                        label3.text: model.delay > 0 ? model.delay + " ms"
                                    : (model.delay < 0 ? i18n("timeout") : "—")
                        // The delay colors are picked to sit on the page, not
                        // on the selection: there the value takes the row's
                        // own text color
                        label3.color: _memberDelegate.isCurrentItem ? control.Maui.Theme.highlightedTextColor
                                                                    : Klash.KlashTheme.delayColor(model.delay)
                        label3.font.bold: true
                        // The ✓ repeats the selection beyond its color
                        // (docs/UX.md §7): it rides under the delay, in the
                        // row's own ink on the highlighted background
                        label4.text: _memberDelegate.isCurrentItem ? "✓" : ""
                        label4.color: control.Maui.Theme.highlightedTextColor
                        label4.font.bold: true

                        onClicked:
                        {
                            if (!Klash.KlashCore.selectProxy(control.currentGroup, model.name))
                                root.notifyError(i18n("Failed to select %1").arg(model.name))
                        }

                        // Node actions (docs/UX.md §4.2): a right click on
                        // the desktop
                        TapHandler
                        {
                            acceptedButtons: Qt.RightButton
                            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                            onTapped: _nodeMenu.popup()
                        }

                        Menu
                        {
                            id: _nodeMenu

                            MenuItem
                            {
                                text: i18n("Test this node")
                                enabled: Klash.KlashCore.coreRunning
                                onTriggered: Klash.KlashCore.testProxy(_memberDelegate.model.name)
                            }

                            MenuItem
                            {
                                text: i18n("Copy name")
                                onTriggered:
                                {
                                    Klash.KlashTheme.copyToClipboard(_memberDelegate.model.name)
                                    root.notify(i18n("Name copied to the clipboard"))
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
