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

    // Red only for a failed start: a core the user stopped is not an
    // error. The status chip in the head bar uses the same rule, and
    // reads the same startError - lastError also carries select, patch
    // and test failures, which are no failed start
    readonly property bool coreFailed: Klash.KlashCore.startError.length > 0
                                       && !Klash.KlashCore.coreRunning

    // Keyboard hooks (docs/UX.md §3.6), driven by the main window shortcuts
    function refresh()
    {
        Klash.KlashCore.refreshProxies()
        Klash.KlashCore.refreshGeneral()
    }

    headBar.leftContent: NarrowNavMenu {}

    headBar.rightContent: StatusChip {}

    headBar.middleContent: PageTitle
    {
        text: i18n("Klash")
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
            // Kept off the page edges: in a window too narrow for the full
            // column width, the cards would otherwise run into the sidebar
            // and into the window border
            width: Math.min(parent.width - Maui.Style.space.big * 2, Maui.Style.units.gridUnit * 45)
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
                                                             : (control.coreFailed ? Klash.KlashTheme.errorColor
                                                                                   : Klash.KlashTheme.unknownColor))
                    }

                    // Takes the room the button leaves and lets the text
                    // elide in it, so a narrow card shortens the line
                    // instead of pushing the button off
                    ColumnLayout
                    {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 2

                        Label
                        {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            font.bold: true
                            text: Klash.KlashCore.coreRunning ? i18n("Core is running")
                                : (Klash.KlashCore.coreStarting ? i18n("Starting core...") : i18n("Core is stopped"))
                        }

                        Label
                        {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            opacity: 0.7
                            // The address the core actually bound ("*" in a
                            // profile means every interface)
                            readonly property string host: Klash.KlashCore.boundAddress.length === 0 ? "127.0.0.1"
                                                          : (Klash.KlashCore.boundAddress === "*" ? "0.0.0.0"
                                                                                                 : Klash.KlashCore.boundAddress)
                            text: Klash.KlashCore.coreRunning
                                  ? Klash.KlashCore.coreVersion
                                    + " · " + i18n("proxy at %1:%2").arg(host).arg(Klash.KlashCore.mixedPort)
                                  : Klash.KlashCore.coreVersion
                        }
                    }

                    Button
                    {
                        enabled: !Klash.KlashCore.coreStarting
                        text: Klash.KlashCore.coreRunning ? i18n("Stop") : i18n("Start")
                        // Stopping asks first
                        onClicked: Klash.KlashCore.coreRunning ? root.requestStopCore()
                                                               : Klash.KlashCore.startCore()
                    }
                }
            }

            // ---- Startup error banner ----
            Label
            {
                Layout.fillWidth: true
                visible: control.coreFailed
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
                            // On a refusal the checked binding snaps back on
                            // its own; say why instead of flipping silently
                            onClicked: if (!Klash.KlashCore.setMode(modelData.value))
                                           root.notifyError(i18n("Failed to change the mode"))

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
                                color: _segmentButton.checked ? Klash.KlashTheme.textOnInteractive
                                                              : control.Maui.Theme.textColor
                            }
                        }
                    }
                }
            }
        }
    }
}
