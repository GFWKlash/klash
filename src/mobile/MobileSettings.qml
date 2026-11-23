/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import org.maui.klash 1.0 as Klash

// Settings page for mobile (docs/UX.md §4.5, audit A4): the mobile-safe
// subset. The routing mode lives on Home only, so there is one mode control.
// System proxy is a desktop feature; mobile routes traffic through the VPN.
Pane
{
    id: control

    leftPadding: 20
    rightPadding: 20
    topPadding: 0

    // Same grouped cards as the other pages: section header, then rows
    ColumnLayout
    {
        width: parent.width
        spacing: 0

        // ---- Core ----
        Label
        {
            Layout.topMargin: 4
            Layout.bottomMargin: 8
            font.weight: Font.Bold
            text: qsTr("Core")
        }

        ListRow
        {
            Layout.fillWidth: true
            first: true
            last: !Klash.Vpn.supported ? false : true
            title: qsTr("Log level")
            onClicked: _logLevel.popup.open()

            ComboBox
            {
                id: _logLevel
                implicitWidth: 140
                flat: true
                model: [qsTr("Debug"), qsTr("Info"), qsTr("Warning"), qsTr("Error"), qsTr("Silent")]
                // logLevel is never -1: while stopped it reports the level
                // the next start uses
                currentIndex: Klash.KlashCore.logLevel
                onActivated:
                {
                    Klash.KlashCore.logLevel = currentIndex
                    root.notify(Klash.KlashCore.coreRunning ? qsTr("Applied")
                                                            : qsTr("Applies when you connect"))
                }
            }
        }

        ListRow
        {
            // With a VPN the user connects explicitly; auto-start would
            // pop the system consent dialog at launch
            visible: !Klash.Vpn.supported
            Layout.fillWidth: true
            first: false
            last: true
            title: qsTr("Start the core at launch")
            onClicked: _autoStart.toggle(), _autoStart.toggled()

            Switch
            {
                id: _autoStart
                checked: Klash.KlashCore.startCoreAtLaunch
                onToggled:
                {
                    Klash.KlashCore.startCoreAtLaunch = checked
                    root.notify(qsTr("Applied"))
                }
            }
        }

        // ---- About ----
        Label
        {
            Layout.topMargin: 24
            Layout.bottomMargin: 8
            font.weight: Font.Bold
            text: qsTr("About")
        }

        ListRow
        {
            Layout.fillWidth: true
            first: true
            last: false
            title: qsTr("Klash")
            subtitle: qsTr("mihomo %1").arg(Klash.KlashCore.coreVersion)
        }

        ListRow
        {
            Layout.fillWidth: true
            first: false
            last: true
            title: qsTr("Connection")
            subtitle: Klash.Vpn.supported ? qsTr("Through the system VPN")
                                          : qsTr("Local proxy (no VPN on this platform)")
        }
    }
}
