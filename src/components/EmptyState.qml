/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Empty-state placeholder (docs/UX.md §3.1): a title, one line of
// explanation and the actions that lead out of the empty state. Every
// list must define its empty state - blank areas are forbidden.
//
// Pure Qt Quick Controls so the desktop and mobile builds share it; the
// host positions and centers it.
ColumnLayout
{
    id: control

    property string title: ""
    property string description: ""

    // Action buttons; the first one is the primary CTA
    default property alias actions: _actionsRow.data

    spacing: 8

    Label
    {
        Layout.alignment: Qt.AlignHCenter
        font.bold: true
        text: control.title
    }

    // The description wraps in a centered column of at most 320px. Not
    // Layout.maximumWidth (a layout inherits its children's maximum, which
    // capped the whole state and pinned it left) and not padding derived
    // from the width (a layout loop): a zero-implicit-width wrapper takes
    // whatever width the host gives and the label sizes inside it
    Item
    {
        Layout.fillWidth: true
        implicitHeight: _description.implicitHeight

        Label
        {
            id: _description
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(parent.width, 320)
            // Dimmed, but not below 4.5:1 with the darkest ink the mobile
            // styles use for it
            opacity: 0.68
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            text: control.description
        }
    }

    RowLayout
    {
        id: _actionsRow
        Layout.alignment: Qt.AlignHCenter
        Layout.topMargin: 8
        spacing: 8
    }
}
