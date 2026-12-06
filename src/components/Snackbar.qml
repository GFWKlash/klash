/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import org.maui.klash 1.0 as Klash

// Floating bottom feedback bar (docs/UX.md §3.2): success messages auto-
// dismiss after 3s, error messages stay until closed. Every write
// operation must surface its outcome through one of the two - silent
// failures are forbidden.
//
// Pure Qt Quick Controls so the desktop and mobile builds can share it.
// The dark-surface/white-text look is the snackbar convention and works
// on both light and dark themes.
Rectangle
{
    id: control

    function show(message)
    {
        _open(message, false)
    }

    function showError(message)
    {
        _open(message, true)
    }

    function _open(message, error)
    {
        _label.text = message
        _isError = error
        _dismissTimer.interval = error ? errorTimeout : 3000
        if (_dismissTimer.interval > 0)
            _dismissTimer.restart() // re-showing resets the countdown
        else
            _dismissTimer.stop()
        opacity = 1
    }

    function dismiss()
    {
        _dismissTimer.stop()
        opacity = 0
    }

    // ms before an error hides itself; 0 keeps it until closed (desktop,
    // where errors must not slip by unnoticed). Mobile uses a timeout:
    // a sticky bar there covers controls and follows across tabs
    property int errorTimeout: 0
    // Qt.BottomEdge (desktop) or Qt.TopEdge (mobile: clear of the tab
    // bar and of the input fields that sit at the bottom of pages)
    property int edge: Qt.BottomEdge
    // Space to keep clear at the top edge (status bar / notch)
    property real topInset: 0
    // Optional shortcut beside the message, e.g. "View logs" on an error
    // (docs/UX.md §3.2); cleared by the next message without one
    property string actionText: ""
    signal actioned()

    property bool _isError: false

    anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
    y: !parent ? 0
       : edge === Qt.TopEdge ? topInset + 8
       : parent.height - height - 24

    width: Math.min(parent ? parent.width - 48 : 480, 480)
    height: _row.implicitHeight + 20
    radius: 10
    color: Qt.rgba(0.12, 0.13, 0.14, 0.96)
    opacity: 0
    enabled: opacity > 0.5
    z: 999

    Behavior on opacity
    {
        NumberAnimation
        {
            duration: Klash.KlashTheme.reducedMotion ? 0 : 150
        }
    }

    Timer
    {
        id: _dismissTimer
        interval: 3000
        onTriggered: control.opacity = 0
    }

    // Tapping anywhere on the bar dismisses it
    TapHandler
    {
        onTapped: control.dismiss()
    }

    RowLayout
    {
        id: _row
        anchors.fill: parent
        anchors.margins: 10
        spacing: 8

        Label
        {
            id: _label
            Layout.fillWidth: true
            color: "#ffffff"
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight
        }

        ToolButton
        {
            visible: control.actionText.length > 0
            text: control.actionText
            Accessible.name: text
            contentItem: Label
            {
                text: parent.text
                color: "#ffffff"
                font.bold: true
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
            onClicked:
            {
                control.actioned()
                control.dismiss()
            }
        }

        ToolButton
        {
            visible: control._isError
            // U+00D7 is in every UI font (Roboto, SF); U+2715 is not
            text: "×"
            Accessible.name: qsTr("Dismiss")
            contentItem: Label
            {
                text: parent.text
                color: "#ffffff"
                font.pointSize: 11
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
            onClicked: control.dismiss()
        }
    }
}
