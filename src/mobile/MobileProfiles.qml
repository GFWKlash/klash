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
    function formatBytes(bytes)
    {
        if (bytes < 1024)
            return bytes + " B"

        const units = ["KB", "MB", "GB", "TB"]
        let value = bytes / 1024
        let unit = 0

        while (value >= 1024 && unit < units.length - 1)
        {
            value /= 1024
            unit++
        }

        return (unit < 2 ? value.toFixed(1) : value.toFixed(2)) + " " + units[unit]
    }

    function formatDate(secs)
    {
        return secs > 0 ? new Date(secs * 1000).toLocaleDateString() : ""
    }

    ColumnLayout
    {
        anchors.fill: parent
        spacing: 8

        Label
        {
            x: 16
            topPadding: 12
            opacity: 0.6
            text: qsTr("%1 profiles").arg(Klash.Profiles.profiles.length)
        }

        ListView
        {
            Layout.fillWidth: true
            Layout.fillHeight: true
            model: Klash.Profiles.profiles
            clip: true

            delegate: ItemDelegate
            {
                id: _profileDelegate

                required property var modelData
                required property int index

                width: ListView.view ? ListView.view.width : 0
                height: 72
                highlighted: modelData.id === Klash.Profiles.activeProfile

                contentItem: RowLayout
                {
                    spacing: 12

                    ColumnLayout
                    {
                        Layout.fillWidth: true
                        spacing: 2

                        Label
                        {
                            font.weight: Font.Bold
                            text: modelData.name + (modelData.id === Klash.Profiles.activeProfile
                                                    ? "  ·  " + qsTr("active") : "")
                        }

                        Label
                        {
                            opacity: 0.6
                            font.pixelSize: 12
                            elide: Text.ElideMiddle
                            Layout.fillWidth: true
                            text: (modelData.source.startsWith("http") ? modelData.source : qsTr("local file"))
                                  + "  ·  " + qsTr("updated %1").arg(control.formatDate(modelData.updated))
                        }

                        Label
                        {
                            visible: modelData.total > 0
                            font.pixelSize: 12
                            color: "#ff9800"
                            text: control.formatBytes(modelData.download + modelData.upload)
                                  + " / " + control.formatBytes(modelData.total)
                                  + (modelData.expire > 0
                                     ? "  ·  " + qsTr("expires %1").arg(control.formatDate(modelData.expire))
                                     : "")
                        }
                    }

                    ToolButton
                    {
                        visible: modelData.source.startsWith("http")
                        text: qsTr("Update")
                        onClicked: Klash.Profiles.updateProfile(modelData.id)
                    }

                    ToolButton
                    {
                        text: qsTr("Remove")
                        onClicked: Klash.Profiles.removeProfile(modelData.id)
                    }
                }

                onClicked: Klash.Profiles.activate(modelData.id)
            }
        }

        RowLayout
        {
            Layout.fillWidth: true

            TextField
            {
                id: _urlField
                Layout.fillWidth: true
                Layout.margins: 8
                placeholderText: qsTr("Subscription URL")
            }

            Button
            {
                Layout.margins: 8
                enabled: _urlField.text.length > 0
                text: qsTr("Import")
                onClicked:
                {
                    Klash.Profiles.importFromUrl(_urlField.text.trim(), "")
                    _urlField.clear()
                }
            }
        }

        Label
        {
            x: 16
            visible: Klash.KlashCore.lastError.length > 0
            color: "#f44336"
            Layout.fillWidth: true
            wrapMode: Text.WrapAnywhere
            text: Klash.KlashCore.lastError
        }
    }
}
