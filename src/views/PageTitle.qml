/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import org.mauikit.controls as Maui

// The logo and the page name in the head bar, the same on every page. This
// is the one place for the logo's size and for its gap to the name: each
// page used to carry its own copy, and they had drifted apart, with a
// larger logo on Home and the name pushed away from it there.
RowLayout
{
    id: control

    property string text: ""

    // Never wider than its content: a row that may grow hands the spare
    // room to its label, and the name drifts off the logo
    Layout.maximumWidth: implicitWidth
    spacing: Maui.Style.space.small

    Image
    {
        sourceSize.height: Maui.Style.iconSizes.medium
        sourceSize.width: Maui.Style.iconSizes.medium
        source: "qrc:/assets/logo.png"
    }

    Label
    {
        font.bold: true
        text: control.text
    }
}
