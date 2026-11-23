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

    ColumnLayout
    {
        width: parent.width
        spacing: 12

        // ---- Core ----
        Label
        {
            leftPadding: 16
            topPadding: 8
            font.weight: Font.Bold
            text: qsTr("Core")
        }

        RowLayout
        {
            Layout.fillWidth: true
            Layout.leftMargin: 16
            Layout.rightMargin: 16
            Layout.minimumHeight: 48

            Label { Layout.fillWidth: true; text: qsTr("Log level") }

            ComboBox
            {
                model: [qsTr("Debug"), qsTr("Info"), qsTr("Warning"), qsTr("Error"), qsTr("Silent")]
                currentIndex: Math.max(0, Klash.KlashCore.logLevel)
                onActivated:
                {
                    Klash.KlashCore.logLevel = currentIndex
                    root.notify(qsTr("Applied"))
                }
            }
        }

        RowLayout
        {
            // With a VPN the user connects explicitly; auto-start would
            // pop the system consent dialog at launch
            visible: !Klash.Vpn.supported
            Layout.fillWidth: true
            Layout.leftMargin: 16
            Layout.rightMargin: 16
            Layout.minimumHeight: 48

            Label { Layout.fillWidth: true; text: qsTr("Start the core at launch") }

            Switch
            {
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
            leftPadding: 16
            topPadding: 8
            font.weight: Font.Bold
            text: qsTr("About")
        }

        ColumnLayout
        {
            Layout.fillWidth: true
            Layout.leftMargin: 16
            Layout.rightMargin: 16
            spacing: 2

            Label { text: qsTr("Klash") }
            Label
            {
                opacity: 0.6
                font.pointSize: 10
                text: qsTr("mihomo %1").arg(Klash.KlashCore.coreVersion)
            }
            Label
            {
                opacity: 0.6
                font.pointSize: 10
                text: Klash.Vpn.supported ? qsTr("Connects through the system VPN")
                                          : qsTr("Runs as a local proxy (no VPN on this platform)")
            }
        }
    }
}
