/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls

import org.maui.klash 1.0 as Klash

// Filled call-to-action button with the same type and proportions as the
// Connect button. The styles' own highlighted Button hugs its label (no
// side padding, small corners, body-size text), which looks cramped next
// to the rest of the page.
Button
{
    id: control

    // Secondary look: accent text on a light accent fill (iOS "tinted"),
    // for the less prominent action of a pair, e.g. Disconnect
    property bool tinted: false

    implicitHeight: 44
    leftPadding: 20
    rightPadding: 20
    font.pointSize: 13
    font.weight: Font.DemiBold

    background: Rectangle
    {
        radius: 10
        readonly property color accent: control.palette.accent

        color: !control.enabled ? Qt.rgba(0.46, 0.46, 0.5, 0.2)
             : control.tinted ? Qt.rgba(accent.r, accent.g, accent.b,
                                        (control.palette.window.hslLightness < 0.5 ? 0.1 : 0)
                                        + (control.down ? 0.25 : 0.15))
             : control.down ? Qt.darker(accent, 1.15)
             : accent
    }

    contentItem: Label
    {
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        font: control.font
        color: !control.enabled ? Qt.rgba(0.5, 0.5, 0.5, 1)
             : control.tinted ? control.palette.accent : Klash.KlashTheme.textOnInteractive
        text: control.text
    }
}
