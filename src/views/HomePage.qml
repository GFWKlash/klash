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
import "../components"

Maui.Page
{
    id: control

    // Show headbar when the sidebar is collapsed
    headBar.visible: !root.isWide

    headBar.leftContent: NavMenuButton
    {
        onNavigate: (index) => root.openPage(index)
    }

    headBar.rightContent: StatusChip {}

    headBar.middleContent: RowLayout
    {
        spacing: 2
        Layout.maximumWidth: 500
        Layout.minimumWidth: 0

        Image
        {
            sourceSize.height: Maui.Style.iconSizes.big
            sourceSize.width: Maui.Style.iconSizes.big
            source: "qrc:/assets/logo.png"
        }

        Label
        {
            font.bold: true
            text: i18n("Klash")
        }
    }

    // First-run onboarding (docs/UX.md §4.1): without any profile the home
    // content is replaced by a guided CTA
    EmptyState
    {
        anchors.centerIn: parent
        visible: Klash.Profiles.profiles.length === 0
        title: i18n("Welcome to Klash")
        description: i18n("Import a Clash subscription or a local configuration file to set the core up, then start it from here.")
        Button
        {
            text: i18n("Add a profile")
            onClicked: root.openPage(2)
        }
    }

    Flickable
    {
        anchors.fill: parent
        visible: Klash.Profiles.profiles.length > 0
        contentWidth: width
        contentHeight: _mainLayout.implicitHeight + Maui.Style.space.big * 2
        clip: true

        ScrollBar.vertical: ScrollBar {}

        ColumnLayout
        {
            id: _mainLayout
            width: Math.min(parent.width, Maui.Style.units.gridUnit * 45)
            anchors.horizontalCenter: parent.horizontalCenter
            y: Maui.Style.space.big
            spacing: Maui.Style.space.medium

            // ---- Core status card ----
            Rectangle
            {
                Layout.fillWidth: true
                implicitHeight: _coreRow.implicitHeight + Maui.Style.space.big * 2
                radius: Maui.Style.radiusV
                color: control.Maui.Theme.alternateBackgroundColor

                RowLayout
                {
                    id: _coreRow
                    anchors.fill: parent
                    anchors.margins: Maui.Style.space.big
                    spacing: Maui.Style.space.medium

                    Rectangle
                    {
                        id: _statusDot
                        Layout.preferredWidth: 14
                        Layout.preferredHeight: 14
                        radius: 7
                        color: Klash.KlashCore.coreRunning ? Klash.KlashTheme.successColor
                             : (Klash.KlashCore.coreStarting ? Klash.KlashTheme.warningColor
                                                             : Klash.KlashTheme.errorColor)
                    }

                    ColumnLayout
                    {
                        spacing: 2

                        Label
                        {
                            font.bold: true
                            text: Klash.KlashCore.coreRunning ? i18n("Core is running")
                                : (Klash.KlashCore.coreStarting ? i18n("Starting core...") : i18n("Core is stopped"))
                        }

                        Label
                        {
                            opacity: 0.7
                            text: Klash.KlashCore.coreRunning
                                  ? Klash.KlashCore.coreVersion + " · " + Klash.KlashCore.externalController
                                    + " · " + i18n("mixed port %1").arg(Klash.KlashCore.mixedPort)
                                  : Klash.KlashCore.coreVersion
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Button
                    {
                        enabled: !Klash.KlashCore.coreStarting
                        text: Klash.KlashCore.coreRunning ? i18n("Stop") : i18n("Start")
                        onClicked: Klash.KlashCore.coreRunning ? Klash.KlashCore.stopCore()
                                                               : Klash.KlashCore.startCore()
                    }
                }
            }

            // ---- Startup error banner ----
            Label
            {
                Layout.fillWidth: true
                visible: Klash.KlashCore.lastError.length > 0 && !Klash.KlashCore.coreRunning
                text: Klash.KlashCore.lastError
                color: Klash.KlashTheme.errorColor
                wrapMode: Text.WrapAnywhere
            }

            // ---- Traffic cards ----
            RowLayout
            {
                Layout.fillWidth: true
                spacing: Maui.Style.space.medium

                Repeater
                {
                    model: [
                        { title: i18n("Upload"), arrow: "↑", up: true },
                        { title: i18n("Download"), arrow: "↓", up: false }
                    ]

                    Rectangle
                    {
                        required property var modelData

                        Layout.fillWidth: true
                        implicitHeight: _trafficCol.implicitHeight + Maui.Style.space.big * 2
                        radius: Maui.Style.radiusV
                        color: control.Maui.Theme.alternateBackgroundColor

                        ColumnLayout
                        {
                            id: _trafficCol
                            anchors.fill: parent
                            anchors.margins: Maui.Style.space.big
                            spacing: Maui.Style.space.tiny

                            Label
                            {
                                opacity: 0.7
                                text: modelData.arrow + " " + modelData.title
                            }

                            Label
                            {
                                font.pointSize: Maui.Style.defaultFontSize * 1.3
                                font.bold: true
                text: Klash.KlashTheme.formatBytes(modelData.up ? Klash.KlashCore.realtimeUp
                                                                : Klash.KlashCore.realtimeDown) + "/s"
                            }

                            Label
                            {
                                opacity: 0.7
                                text: i18n("total %1").arg(Klash.KlashTheme.formatBytes(modelData.up ? Klash.KlashCore.totalUp
                                                                                                    : Klash.KlashCore.totalDown))
                            }
                        }
                    }
                }
            }

            // ---- Mode card ----
            Rectangle
            {
                Layout.fillWidth: true
                implicitHeight: _modeRow.implicitHeight + Maui.Style.space.big * 2
                radius: Maui.Style.radiusV
                color: control.Maui.Theme.alternateBackgroundColor

                RowLayout
                {
                    id: _modeRow
                    anchors.fill: parent
                    anchors.margins: Maui.Style.space.big
                    spacing: Maui.Style.space.medium

                    Label
                    {
                        font.bold: true
                        text: i18n("Mode")
                    }

                    Item { Layout.fillWidth: true }

                    // Segmented single-choice control (docs/UX.md §4.1)
                    ButtonGroup { id: _modeGroup }

                    Repeater
                    {
                        // Mode enum follows mihomo: Global=0, Rule=1, Direct=2
                        model: [
                            { label: i18n("Global"), value: 0 },
                            { label: i18n("Rule"), value: 1 },
                            { label: i18n("Direct"), value: 2 }
                        ]

                        delegate: AbstractButton
                        {
                            id: _segmentButton

                            required property var modelData

                            hoverEnabled: true
                            implicitWidth: _segmentLabel.implicitWidth + Maui.Style.space.big
                            implicitHeight: Maui.Style.iconSizes.medium + Maui.Style.space.medium

                            ButtonGroup.group: _modeGroup
                            checkable: true
                            checked: Klash.KlashCore.mode === modelData.value
                            onClicked: Klash.KlashCore.setMode(modelData.value)

                            background: Rectangle
                            {
                                radius: Maui.Style.radiusV
                                color: _segmentButton.checked ? Klash.KlashTheme.interactiveColor
                                        : (_segmentButton.hovered ? control.Maui.Theme.hoverColor
                                                                  : "transparent")
                            }

                            contentItem: Label
                            {
                                id: _segmentLabel

                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                text: _segmentButton.modelData.label
                                color: _segmentButton.checked ? "#ffffff"
                                                              : control.Maui.Theme.textColor
                            }
                        }
                    }
                }
            }
        }
    }
}
