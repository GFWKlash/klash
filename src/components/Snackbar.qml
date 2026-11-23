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
        if (error)
            _dismissTimer.stop()
        else
            _dismissTimer.restart() // re-showing resets the countdown
        opacity = 1
    }

    property bool _isError: false

    anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
    anchors.bottom: parent ? parent.bottom : undefined
    anchors.bottomMargin: 24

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
            visible: control._isError
            // U+00D7 is in every UI font (Roboto, SF); U+2715 is not
            text: "×"
            contentItem: Label
            {
                text: parent.text
                color: "#ffffff"
                font.pointSize: 11
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
            onClicked: control.opacity = 0
        }
    }
}
