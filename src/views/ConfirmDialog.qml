/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// A question with two answers, for an action that cannot be taken back:
// the text says what happens, the action button carries it out and
// confirmed() reports that. The Home page's Stop button, the status chip's
// menu and the tray menu ask through one before the core is stopped
// (docs/UX.md §3.3), the Profiles page before a profile is removed.
Dialog
{
    id: control

    // What is asked, and the name of the button that says yes
    property string text: ""
    property string actionText: ""

    signal confirmed()

    anchors.centerIn: Overlay.overlay
    width: Math.min(parent ? parent.width * 0.8 : 440, 440)
    modal: true

    onAccepted: confirmed()

    Label
    {
        // From the dialog's fixed width, not availableWidth (a binding
        // loop through the style's implicit size)
        width: control.width - control.leftPadding - control.rightPadding
        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
        text: control.text
    }

    footer: DialogButtonBox
    {
        // The style's default footer, with the buttons spelled out as
        // there is no standard one for every action. The box lays its
        // buttons out in a grid, so they fill it as the standard ones do;
        // left to their own size, they end up stacked in a corner. Cancel
        // leads, as on macOS. The box only reports clicks on buttons that
        // carry a role, so the outcome is wired up here.
        padding: control.padding

        onAccepted: control.accept()
        onRejected: control.reject()

        Button
        {
            // Takes the dialog's first focus, wherever the platform puts
            // the buttons: Return alone only ever cancels
            focus: true

            Layout.fillWidth: true

            text: i18n("Cancel")
            DialogButtonBox.buttonRole: DialogButtonBox.RejectRole
        }

        Button
        {
            Layout.fillWidth: true

            text: control.actionText
            DialogButtonBox.buttonRole: DialogButtonBox.AcceptRole
        }
    }
}
