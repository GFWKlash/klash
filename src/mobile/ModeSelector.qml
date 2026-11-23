/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import org.maui.klash 1.0 as Klash

// Segmented single-choice control for the routing mode (docs/UX.md §4.1).
// The only mode control on mobile, so the mode always looks the same.
RowLayout
{
    id: control

    spacing: 6

    ButtonGroup { id: _group }

    Repeater
    {
        // mihomo mode enum: Global=0, Rule=1, Direct=2
        model: [ { label: qsTr("Rule"), value: 1 },
                 { label: qsTr("Global"), value: 0 },
                 { label: qsTr("Direct"), value: 2 } ]

        delegate: AbstractButton
        {
            id: _segment

            required property var modelData
            required property int index

            Layout.fillWidth: true
            Layout.preferredHeight: 40
            ButtonGroup.group: _group
            checkable: true
            checked: Klash.KlashCore.mode === modelData.value
            enabled: Klash.KlashCore.coreRunning

            Accessible.role: Accessible.RadioButton
            Accessible.name: modelData.label

            background: Rectangle
            {
                radius: 8
                color: _segment.checked ? Klash.KlashTheme.interactiveColor : "transparent"
                border.width: 1
                border.color: _segment.checked ? Klash.KlashTheme.interactiveColor
                                               : Qt.rgba(0.5, 0.5, 0.5, 0.35)
                opacity: _segment.enabled ? 1 : 0.5
            }

            contentItem: Label
            {
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: _segment.modelData.label
                font.weight: _segment.checked ? Font.DemiBold : Font.Normal
                color: _segment.checked ? "#ffffff" : palette.windowText
            }

            onClicked: Klash.KlashCore.setMode(modelData.value)
        }
    }
}
