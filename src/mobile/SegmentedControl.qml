/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// iOS-style segmented control: a tinted track with the selected segment
// raised as a pill. Segments always share the width equally.
//
// The owner keeps currentIndex: a tap only emits activated(index), so a
// binding such as `currentIndex: modes.indexOf(core.mode)` stays intact.
Control
{
    id: control

    // Segment labels
    property var model: []
    property int currentIndex: -1

    signal activated(int index)

    readonly property bool _dark: palette.window.hslLightness < 0.5

    // A primary touch target (docs/UX.md §5): the mode selector is how
    // traffic gets routed, it does not ride at 36
    implicitHeight: 44
    padding: 2

    background: Rectangle
    {
        radius: 9
        color: control._dark ? Qt.rgba(0.46, 0.46, 0.5, 0.24) : Qt.rgba(0.46, 0.46, 0.5, 0.12)
        opacity: control.enabled ? 1 : 0.5
    }

    contentItem: RowLayout
    {
        spacing: 2

        Repeater
        {
            model: control.model

            delegate: AbstractButton
            {
                id: _segment

                required property var modelData
                required property int index

                readonly property bool selected: index === control.currentIndex

                Layout.fillWidth: true
                // Equal shares whatever the label lengths
                Layout.preferredWidth: 1
                Layout.fillHeight: true

                Accessible.role: Accessible.RadioButton
                Accessible.name: modelData
                Accessible.checked: selected

                background: Rectangle
                {
                    radius: 7
                    color: !_segment.selected ? "transparent"
                         : control._dark ? Qt.rgba(0.39, 0.39, 0.42, 1) : "#ffffff"
                    border.width: _segment.selected && !control._dark ? 0.5 : 0
                    border.color: Qt.rgba(0, 0, 0, 0.04)
                }

                contentItem: Label
                {
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                    font.pointSize: 13
                    font.weight: _segment.selected ? Font.DemiBold : Font.Normal
                    opacity: control.enabled ? 1 : 0.5
                    text: _segment.modelData
                }

                onClicked: control.activated(index)
            }
        }
    }
}
