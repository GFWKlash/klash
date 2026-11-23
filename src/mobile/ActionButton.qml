/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls

// Filled call-to-action button with the same type and proportions as the
// Connect button. The styles' own highlighted Button hugs its label (no
// side padding, small corners, body-size text), which looks cramped next
// to the rest of the page.
Button
{
    id: control

    implicitHeight: 44
    leftPadding: 20
    rightPadding: 20
    font.pointSize: 13
    font.weight: Font.DemiBold

    background: Rectangle
    {
        radius: 10
        color: !control.enabled ? Qt.rgba(0.46, 0.46, 0.5, 0.2)
             : control.down ? Qt.darker(control.palette.accent, 1.15)
             : control.palette.accent // what the style fills Connect with
    }

    contentItem: Label
    {
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        font: control.font
        color: control.enabled ? "#ffffff" : Qt.rgba(0.5, 0.5, 0.5, 1)
        text: control.text
    }
}
