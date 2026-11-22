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
// subset. System proxy and TUN are desktop features (iOS has no QProcess
// helper) and stay hidden here.
Pane
{
    id: control

    ColumnLayout
    {
        width: parent.width
        spacing: 12

        // ---- Mode ----
        Label
        {
            leftPadding: 16
            topPadding: 8
            font.weight: Font.Bold
            text: qsTr("Mode")
        }

        RowLayout
        {
            Layout.fillWidth: true
            Layout.leftMargin: 16
            Layout.rightMargin: 16

            ButtonGroup { id: _modeGroup }

            Repeater
            {
                // mihomo mode enum: Global=0, Rule=1, Direct=2
                model: [ { label: qsTr("Global"), value: 0 },
                         { label: qsTr("Rule"), value: 1 },
                         { label: qsTr("Direct"), value: 2 } ]

                delegate: AbstractButton
                {
                    required property var modelData

                    Layout.fillWidth: true
                    Layout.preferredHeight: 48
                    ButtonGroup.group: _modeGroup
                    checkable: true
                    checked: Klash.KlashCore.mode === modelData.value

                    background: Rectangle
                    {
                        radius: 8
                        color: checked ? Klash.KlashTheme.interactiveColor : "transparent"
                        border.width: 1
                        border.color: checked ? Klash.KlashTheme.interactiveColor
                                              : Qt.rgba(0, 0, 0, 0.15)
                    }

                    contentItem: Label
                    {
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: modelData.label
                        color: checked ? "#ffffff" : palette.windowText
                    }
                }
            }
        }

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
                font.pointSize: 9
                text: qsTr("Core: %1").arg(Klash.KlashCore.coreVersion)
            }
        }
    }
}
