/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import org.mauikit.controls as Maui
import org.maui.klash 1.0 as Klash

Maui.Page
{
    id: control

    // Keyboard hooks (docs/UX.md §3.6), driven by the main window shortcuts
    function refresh()
    {
        Klash.KlashCore.refreshGeneral()
    }

    // The five inbound ports, for the conflict check below
    readonly property var ports: [
        Klash.KlashCore.mixedPort > 0 ? Klash.KlashCore.mixedPort : 7890,
        Klash.KlashCore.httpPort,
        Klash.KlashCore.socksPort,
        // The Redir and TProxy rows exist on Linux only; elsewhere their
        // values must not flag the visible rows the user can actually edit
        Qt.platform.os === "linux" ? Klash.KlashCore.redirPort : 0,
        Qt.platform.os === "linux" ? Klash.KlashCore.tproxyPort : 0
    ]

    // True when another row already took this value (docs/UX.md §4.5);
    // it flags the row without blocking the rest
    function portConflict(port)
    {
        if (port <= 0)
            return false
        let taken = 0
        for (let i = 0; i < ports.length; ++i)
            if (ports[i] === port)
                taken++
        return taken > 1
    }

    headBar.leftContent: NarrowNavMenu {}

    headBar.rightContent: StatusChip {}

    headBar.middleContent: PageTitle
    {
        text: i18n("Settings")
    }

    Flickable
    {
        anchors.fill: parent
        contentWidth: width
        contentHeight: _mainLayout.implicitHeight + Maui.Style.space.big * 2
        clip: true

        ScrollBar.vertical: ScrollBar {}

        ColumnLayout
        {
            id: _mainLayout
            // Kept off the page edges: in a window too narrow for the full
            // column width, the cards would otherwise run into the sidebar
            // and into the window border
            width: Math.min(parent.width - Maui.Style.space.big * 2, Maui.Style.units.gridUnit * 45)
            anchors.horizontalCenter: parent.horizontalCenter
            y: Maui.Style.space.big
            spacing: Maui.Style.space.medium

            // ---- Inbound ports ----
            Card
            {
                title: i18n("Inbound ports")

                SettingRow
                {
                    label: i18n("Mixed port")
                    hint: control.portConflict(control.ports[0]) ? i18n("Same as another port")
                                                                 : i18n("HTTP + SOCKS combined")
                    hintError: control.portConflict(control.ports[0])
                    SpinBox
                    {
                        from: 1
                        to: 65535
                        editable: true
                        // Ports are identifiers, not quantities: no
                        // locale grouping ("62,955")
                        locale: Qt.locale("C")
                        value: Klash.KlashCore.mixedPort > 0 ? Klash.KlashCore.mixedPort : 7890
                        onValueModified:
                        {
                            Klash.KlashCore.mixedPort = value
                            root.notify(i18n("Applied"))
                        }
                    }
                }

                SettingRow
                {
                    label: i18n("HTTP port")
                    hintError: control.portConflict(control.ports[1])
                    hint: hintError ? i18n("Same as another port") : ""
                    SpinBox
                    {
                        from: 0
                        to: 65535
                        editable: true
                        // Ports are identifiers, not quantities: no
                        // locale grouping ("62,955")
                        locale: Qt.locale("C")
                        value: Klash.KlashCore.httpPort
                        onValueModified:
                        {
                            Klash.KlashCore.httpPort = value
                            root.notify(i18n("Applied"))
                        }
                    }
                }

                SettingRow
                {
                    label: i18n("SOCKS port")
                    hintError: control.portConflict(control.ports[2])
                    hint: hintError ? i18n("Same as another port") : ""
                    SpinBox
                    {
                        from: 0
                        to: 65535
                        editable: true
                        // Ports are identifiers, not quantities: no
                        // locale grouping ("62,955")
                        locale: Qt.locale("C")
                        value: Klash.KlashCore.socksPort
                        onValueModified:
                        {
                            Klash.KlashCore.socksPort = value
                            root.notify(i18n("Applied"))
                        }
                    }
                }

                // The transparent-proxy inbounds exist on Linux alone;
                // showing them elsewhere invites editing dead settings
                SettingRow
                {
                    visible: Qt.platform.os === "linux"
                    label: i18n("Redir port")
                    hintError: control.portConflict(control.ports[3])
                    hint: hintError ? i18n("Same as another port")
                                    : i18n("Linux transparent proxy (TCP)")
                    SpinBox
                    {
                        from: 0
                        to: 65535
                        editable: true
                        // Ports are identifiers, not quantities: no
                        // locale grouping ("62,955")
                        locale: Qt.locale("C")
                        value: Klash.KlashCore.redirPort
                        onValueModified:
                        {
                            Klash.KlashCore.redirPort = value
                            root.notify(i18n("Applied"))
                        }
                    }
                }

                SettingRow
                {
                    visible: Qt.platform.os === "linux"
                    label: i18n("TProxy port")
                    hintError: control.portConflict(control.ports[4])
                    hint: hintError ? i18n("Same as another port")
                                    : i18n("Linux transparent proxy (TCP + UDP)")
                    SpinBox
                    {
                        from: 0
                        to: 65535
                        editable: true
                        // Ports are identifiers, not quantities: no
                        // locale grouping ("62,955")
                        locale: Qt.locale("C")
                        value: Klash.KlashCore.tproxyPort
                        onValueModified:
                        {
                            Klash.KlashCore.tproxyPort = value
                            root.notify(i18n("Applied"))
                        }
                    }
                }
            }

            // ---- Core behaviour ----
            Card
            {
                title: i18n("Core")

                SettingRow
                {
                    label: i18n("IPv6")
                    Switch
                    {
                        checked: Klash.KlashCore.ipv6
                        onToggled: Klash.KlashCore.ipv6 = checked
                    }
                }

                SettingRow
                {
                    label: i18n("Allow LAN")
                    Switch
                    {
                        checked: Klash.KlashCore.allowLan
                        onToggled: Klash.KlashCore.allowLan = checked
                    }
                }

                SettingRow
                {
                    label: i18n("Bind address")
                    TextField
                    {
                        Layout.preferredWidth: 160
                        text: Klash.KlashCore.boundAddress
                        onEditingFinished:
                        {
                            Klash.KlashCore.boundAddress = text
                            root.notify(i18n("Applied"))
                        }
                    }
                }

                SettingRow
                {
                    label: i18n("Log level")
                    ComboBox
                    {
                        model: ["Debug", "Info", "Warning", "Error", "Silent"]
                        currentIndex: Math.max(0, Klash.KlashCore.logLevel)
                        onActivated:
                        {
                            Klash.KlashCore.logLevel = currentIndex
                            root.notify(i18n("Applied"))
                        }
                    }
                }
            }

            // ---- GUI preferences ----
            Card
            {
                title: i18n("Application")

                SettingRow
                {
                    label: i18n("Set the system proxy while the core runs")
                    Switch
                    {
                        checked: Klash.KlashCore.systemProxyFollowsCore
                        onToggled:
                        {
                            Klash.KlashCore.systemProxyFollowsCore = checked
                            root.notify(i18n("Applied"))
                        }
                    }
                }

                SettingRow
                {
                    label: i18n("Start the core at launch")
                    Switch
                    {
                        checked: Klash.KlashCore.startCoreAtLaunch
                        onToggled:
                        {
                            Klash.KlashCore.startCoreAtLaunch = checked
                            root.notify(i18n("Applied"))
                            if (checked && !Klash.KlashCore.coreRunning)
                                Klash.KlashCore.startCore()
                        }
                    }
                }

                SettingRow
                {
                    // Motion budget (docs/UX.md §6.5): transitions finish
                    // instantly while it is on
                    label: i18n("Reduce motion")
                    Switch
                    {
                        checked: Klash.KlashTheme.reducedMotion
                        onToggled:
                        {
                            Klash.KlashTheme.reducedMotion = checked
                            root.notify(i18n("Applied"))
                        }
                    }
                }
            }

            // ---- About (docs/UX.md §4.5) ----
            Card
            {
                title: i18n("About")

                SettingRow
                {
                    label: i18n("Version")
                    hint: Qt.application.version.length > 0
                          ? Qt.application.version + "  ·  mihomo " + Klash.KlashCore.coreVersion
                          : "mihomo " + Klash.KlashCore.coreVersion
                }

                SettingRow
                {
                    label: i18n("Source")
                    hint: "github.com/GFWKlash/klash"
                }

                SettingRow
                {
                    label: i18n("License")
                    hint: i18n("GPL 3.0 or later")
                }
            }

            Item { Layout.fillHeight: true }
        }
    }

    // Simple card container with a title and stacked setting rows
    component Card : Rectangle
    {
        id: _card

        property string title: ""
        default property alias content: _cardColumn.data

        Layout.fillWidth: true
        implicitHeight: _cardColumn.implicitHeight + Maui.Style.space.big * 2
        radius: Maui.Style.radiusV
        color: control.Maui.Theme.alternateBackgroundColor

        ColumnLayout
        {
            id: _cardColumn
            anchors.fill: parent
            anchors.margins: Maui.Style.space.big
            spacing: Maui.Style.space.medium

            Label
            {
                font.bold: true
                text: _card.title
            }
        }
    }

    // Label + trailing control row
    component SettingRow : RowLayout
    {
        id: _settingRow

        property string label: ""
        property string hint: ""
        // True paints the hint in the error color (port conflict)
        property bool hintError: false

        // Span the card so every control lines up on the right edge;
        // without it each row hugged its own content
        Layout.fillWidth: true
        spacing: Maui.Style.space.medium

        ColumnLayout
        {
            Layout.fillWidth: true
            spacing: 2

            // fillWidth on the labels too: a layout child without it caps
            // the column at its own width, which kept the control hugging
            // the label instead of lining up on the right
            Label { Layout.fillWidth: true; text: _settingRow.label }
            Label
            {
                Layout.fillWidth: true
                visible: _settingRow.hint.length > 0
                opacity: _settingRow.hintError ? 1 : 0.6
                color: _settingRow.hintError ? _settingRow.Maui.Theme.negativeTextColor
                                             : _settingRow.Maui.Theme.textColor
                font.pointSize: Maui.Style.defaultFontSize * 0.85
                text: _settingRow.hint
            }
        }
    }
}
