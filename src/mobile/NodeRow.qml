/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls

import org.maui.klash 1.0 as Klash

// A proxy node in a group: name, protocol, the last delay as colored text
// and a check on the node the group uses. Shared by the Proxies page and
// the Home sheet so a node looks the same everywhere.
ListRow
{
    id: control

    // > 0 ms, 0 never tested, -1 last test failed
    property int delay: 0
    property string typeString: ""
    property bool supportUdp: false
    property bool selected: false

    subtitle: typeString + (supportUdp ? " · UDP" : "")
    checkmark: selected
    // Delays line up in one column whichever node is selected
    reserveCheckmark: true
    titleColor: selected ? palette.accent : palette.windowText

    Label
    {
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        font.pointSize: 12
        font.weight: control.delay !== 0 ? Font.DemiBold : Font.Normal
        // Never tested is not an error: neutral, not red - secondary like
        // the other subdued text, but still readable
        color: control.delay === 0 ? control.palette.windowText
                                   : Klash.KlashTheme.delayColor(control.delay)
        opacity: control.delay === 0 ? 0.68 : 1
        text: control.delay > 0 ? qsTr("%1 ms").arg(control.delay)
            : control.delay < 0 ? qsTr("Timeout") : "—"
    }
}
