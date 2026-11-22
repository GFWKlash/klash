/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import org.maui.klash 1.0 as Klash

Pane
{
    ColumnLayout
    {
        anchors.fill: parent
        spacing: 0

        RowLayout
        {
            Layout.fillWidth: true

            ComboBox
            {
                Layout.margins: 8
                width: 150
                model: [qsTr("All levels"), qsTr("Debug"), qsTr("Info"), qsTr("Warning"), qsTr("Error")]
                currentIndex: Klash.Logs.levelFilter + 1
                onActivated: Klash.Logs.levelFilter = currentIndex - 1
            }

            Item { Layout.fillWidth: true }

            Button
            {
                Layout.margins: 8
                text: qsTr("Clear")
                onClicked: Klash.Logs.clear()
            }
        }

        ListView
        {
            id: _logView
            Layout.fillWidth: true
            Layout.fillHeight: true
            model: Klash.Logs
            clip: true

            delegate: Label
            {
                required property var model
                required property int index

                width: _logView.width - 16
                x: 8
                topPadding: 2
                wrapMode: Text.WrapAnywhere
                font.family: Klash.KlashTheme.systemFixedFontFamily
                font.pointSize: 8.25
                color: model.level === 3 ? Klash.KlashTheme.errorColor
                     : (model.level === 2 ? Klash.KlashTheme.warningColor
                     : (model.level === 0 ? Klash.KlashTheme.unknownColor : palette.windowText))
                text: model.time + "  " + model.message
            }

            ScrollBar.vertical: ScrollBar {}
        }
    }
}
