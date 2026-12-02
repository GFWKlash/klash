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
                    hint: i18n("HTTP + SOCKS combined")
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

                SettingRow
                {
                    label: i18n("Redir port")
                    hint: i18n("Linux transparent proxy (TCP)")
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
                    label: i18n("TProxy port")
                    hint: i18n("Linux transparent proxy (TCP + UDP)")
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

                // Where there is no system proxy to set (Android, iOS,
                // Windows), the switch would say "Applied" and do nothing
                SettingRow
                {
                    visible: Klash.KlashCore.systemProxySupported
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
                opacity: 0.6
                font.pointSize: Maui.Style.defaultFontSize * 0.85
                text: _settingRow.hint
            }
        }
    }
}
