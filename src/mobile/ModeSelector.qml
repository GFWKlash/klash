/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls

import org.maui.klash 1.0 as Klash

// Single-choice control for the routing mode (docs/UX.md §4.1). The only
// mode control on mobile, so the mode always looks the same. Usable while
// disconnected: the choice is remembered and applied when the core starts.
SegmentedControl
{
    // mihomo mode enum: Global=0, Rule=1, Direct=2
    readonly property var _values: [1, 0, 2]

    model: [qsTr("Rule"), qsTr("Global"), qsTr("Direct")]
    currentIndex: _values.indexOf(Klash.KlashCore.mode)

    onActivated: (index) => Klash.KlashCore.setMode(_values[index])
}
