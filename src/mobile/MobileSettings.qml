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
            showChevron: true
            onClicked: _logLevelMenu.popup(_logLevelValue,
                                           _logLevelValue.width - _logLevelMenu.width,
                                           _logLevelValue.height)

            // The value plus a menu instead of a ComboBox: Material draws
            // ComboBox as a tall outlined box that filled the whole row
            Label
            {
                id: _logLevelValue
                readonly property var names: [qsTr("Debug"), qsTr("Info"), qsTr("Warning"),
                                              qsTr("Error"), qsTr("Silent")]
                anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                opacity: 0.68
                // logLevel is never -1: while stopped it reports the level
                // the next start uses
                text: names[Klash.KlashCore.logLevel] ?? ""

                Menu
                {
                    id: _logLevelMenu
                    // Keep it on screen: right-aligned to the value
                    margins: 8

                    Repeater
                    {
                        model: _logLevelValue.names
                        MenuItem
                        {
                            text: modelData
                            // A check on the current one, not checkboxes:
                            // this is a pick-one list
                            // Every item keeps the icon slot so the labels line up;
                            // the others get a blank icon, since a transparent
                            // icon.color means "don't recolor" to the iOS style
                            icon.source: index === Klash.KlashCore.logLevel
                                         ? "qrc:/org/maui/klash/mobile/icons/check.svg"
                                         : "qrc:/org/maui/klash/mobile/icons/blank.svg"
                            icon.color: palette.accent
                            onTriggered:
                            {
                                Klash.KlashCore.logLevel = index
                                root.notify(Klash.KlashCore.coreRunning ? qsTr("Applied")
                                                                        : qsTr("Applies when you connect"))
                            }
                        }
                    }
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
            // toggle() alone: it emits toggled() itself, and the second
            // emission ran the handler twice per tap
            onClicked: _autoStart.toggle()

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

        // ---- Application ----
        Label
        {
            Layout.topMargin: 24
            Layout.bottomMargin: 8
            font.weight: Font.Bold
            text: qsTr("Application")
        }

        // Motion budget (docs/UX.md §6.5): transitions finish instantly
        // while it is on
        ListRow
        {
            Layout.fillWidth: true
            first: true
            last: true
            title: qsTr("Reduce motion")
            onClicked: _reduceMotion.toggle()

            Switch
            {
                id: _reduceMotion
                checked: Klash.KlashTheme.reducedMotion
                onToggled:
                {
                    Klash.KlashTheme.reducedMotion = checked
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
            subtitle: Klash.KlashCore.tunActive || (Klash.Vpn.supported && !Klash.KlashCore.coreRunning)
                      ? qsTr("Through the system VPN")
                      : qsTr("Local proxy on 127.0.0.1:%1").arg(Klash.KlashCore.mixedPort)
        }
    }
}
