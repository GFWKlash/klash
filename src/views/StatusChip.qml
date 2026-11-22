/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.mauikit.controls as Maui
import org.maui.klash 1.0 as Klash

// Persistent status chip (docs/UX.md §2.5): core state dot, active mode
// and the system proxy state, visible and actionable from every page.
// Tapping opens the quick controls: start/stop, mode and the system
// proxy toggle (ClashX semantics).
AbstractButton
{
    id: control

    readonly property bool coreFailed: Klash.KlashCore.lastError.length > 0
                                       && !Klash.KlashCore.coreRunning

    readonly property color stateColor: Klash.KlashCore.coreRunning ? Klash.KlashTheme.successColor
                                        : (Klash.KlashCore.coreStarting ? Klash.KlashTheme.warningColor
                                                                        : (coreFailed ? Klash.KlashTheme.errorColor
                                                                                      : Klash.KlashTheme.unknownColor))

    readonly property string modeName: Klash.KlashCore.mode === 0 ? i18n("Global")
                                       : (Klash.KlashCore.mode === 2 ? i18n("Direct") : i18n("Rule"))

    hoverEnabled: true
    implicitHeight: Maui.Style.iconSizes.medium + Maui.Style.space.small

    background: Rectangle
    {
        radius: Maui.Style.radiusV
        color: control.hovered ? control.Maui.Theme.hoverColor : "transparent"
    }

    contentItem: RowLayout
    {
        spacing: Maui.Style.space.small

        Rectangle
        {
            Layout.preferredWidth: 10
            Layout.preferredHeight: 10
            radius: 5
            color: control.stateColor
        }

        Label
        {
            text: control.modeName
                  + (Klash.KlashCore.systemProxyActive ? "  ·  " + i18n("System proxy on")
                                                       : "")
        }

        Kirigami.Icon
        {
            Layout.preferredWidth: Maui.Style.iconSizes.tiny
            Layout.preferredHeight: Maui.Style.iconSizes.tiny
            isMask: true
            source: "arrow-down"
            color: control.Maui.Theme.textColor
        }
    }

    Menu
    {
        id: _menu

        y: control.height

        MenuItem
        {
            text: Klash.KlashCore.coreRunning ? i18n("Stop core") : i18n("Start core")
            enabled: !Klash.KlashCore.coreStarting
            onTriggered: Klash.KlashCore.coreRunning ? Klash.KlashCore.stopCore()
                                                     : Klash.KlashCore.startCore()
        }

        MenuSeparator {}

        // mihomo mode enum: Global=0, Rule=1, Direct=2
        MenuItem
        {
            checkable: true
            checked: Klash.KlashCore.mode === 0
            text: i18n("Global")
            onTriggered: Klash.KlashCore.setMode(0)
        }

        MenuItem
        {
            checkable: true
            checked: Klash.KlashCore.mode === 1
            text: i18n("Rule")
            onTriggered: Klash.KlashCore.setMode(1)
        }

        MenuItem
        {
            checkable: true
            checked: Klash.KlashCore.mode === 2
            text: i18n("Direct")
            onTriggered: Klash.KlashCore.setMode(2)
        }

        MenuSeparator {}

        MenuItem
        {
            checkable: true
            checked: Klash.KlashCore.systemProxyActive
            text: i18n("System proxy")
            enabled: Klash.KlashCore.coreRunning
            onTriggered: Klash.KlashCore.systemProxyActive
                         ? Klash.KlashCore.clearSystemProxy()
                         : Klash.KlashCore.applySystemProxy()
        }
    }

    onClicked: _menu.open()
}
