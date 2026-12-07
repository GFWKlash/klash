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

// Persistent status chip (docs/UX.md §2.5): the core state, the active mode
// and the system proxy state, visible and actionable from every page. The
// state is both colored and spelled out.
// Tapping opens the quick controls: start/stop, mode and the system
// proxy toggle (ClashX semantics).
AbstractButton
{
    id: control

    // startError, not lastError: select, patch and test failures also write
    // the latter, and a stale one of those must not call a stopped core a
    // failed start
    readonly property bool coreFailed: Klash.KlashCore.startError.length > 0
                                       && !Klash.KlashCore.coreRunning

    readonly property color stateColor: Klash.KlashCore.coreRunning ? Klash.KlashTheme.successColor
                                        : (Klash.KlashCore.coreStarting ? Klash.KlashTheme.warningColor
                                                                        : (coreFailed ? Klash.KlashTheme.errorColor
                                                                                      : Klash.KlashTheme.unknownColor))

    readonly property string modeName: Klash.KlashCore.mode === 0 ? i18n("Global")
                                       : (Klash.KlashCore.mode === 2 ? i18n("Direct") : i18n("Rule"))

    // The core state is spelled out; the dot only repeats it
    readonly property string stateName: Klash.KlashCore.coreRunning ? i18n("Running")
                                      : (Klash.KlashCore.coreStarting ? i18n("Starting…")
                                       : (coreFailed ? i18n("Start failed") : i18n("Stopped")))

    hoverEnabled: true
    implicitHeight: Maui.Style.iconSizes.medium + Maui.Style.space.small
    // The bar puts no trailing space after its last item, so keep the arrow
    // off the window edge here
    rightPadding: Maui.Style.space.medium

    // The label is not the button's text property, so name it for assistive
    // technology
    Accessible.name: control.stateName + ", " + control.modeName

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

        // A failed start is the one state that needs action: a second cue
        // next to the colored text, for when color alone is not enough
        Kirigami.Icon
        {
            visible: control.coreFailed
            Layout.preferredWidth: Maui.Style.iconSizes.small
            Layout.preferredHeight: Maui.Style.iconSizes.small
            isMask: true
            source: "emblem-error"
            color: Klash.KlashTheme.errorColor
        }

        Label
        {
            text: control.stateName + "  ·  " + control.modeName
                  + (Klash.KlashCore.systemProxyActive ? "  ·  " + i18n("System proxy on")
                                                       : "")
            color: control.coreFailed ? Klash.KlashTheme.errorColor
                                      : control.Maui.Theme.textColor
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
            // Stopping asks first
            onTriggered: Klash.KlashCore.coreRunning ? root.requestStopCore()
                                                     : Klash.KlashCore.startCore()
        }

        MenuSeparator {}

        // mihomo mode enum: Global=0, Rule=1, Direct=2. A refused change
        // snaps its check back through the mode binding; the snackbar says
        // so, as on the Home segments.
        MenuItem
        {
            checkable: true
            checked: Klash.KlashCore.mode === 0
            text: i18n("Global")
            onTriggered: if (!Klash.KlashCore.setMode(0))
                             root.notifyError(i18n("Failed to change the mode"))
        }

        MenuItem
        {
            checkable: true
            checked: Klash.KlashCore.mode === 1
            text: i18n("Rule")
            onTriggered: if (!Klash.KlashCore.setMode(1))
                             root.notifyError(i18n("Failed to change the mode"))
        }

        MenuItem
        {
            checkable: true
            checked: Klash.KlashCore.mode === 2
            text: i18n("Direct")
            onTriggered: if (!Klash.KlashCore.setMode(2))
                             root.notifyError(i18n("Failed to change the mode"))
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
