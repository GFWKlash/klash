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
    id: control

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
                            font.pointSize: 9
                            elide: Text.ElideMiddle
                            Layout.fillWidth: true
                            text: (modelData.source.startsWith("http") ? modelData.source : qsTr("local file"))
                                  + "  ·  " + qsTr("updated %1").arg(control.formatDate(modelData.updated))
                        }

                        Label
                        {
                            visible: modelData.total > 0
                            font.pointSize: 9
                            color: Klash.KlashTheme.warningColor
                            text: Klash.KlashTheme.formatBytes(modelData.download + modelData.upload)
                                  + " / " + Klash.KlashTheme.formatBytes(modelData.total)
                                  + (modelData.expire > 0
                                     ? "  ·  " + qsTr("expires %1").arg(control.formatDate(modelData.expire))
                                     : "")
                        }
                    }

                    // Row-level overflow menu with 48dp touch target
                    // (docs/UX.md §5)
                    ToolButton
                    {
                        width: 48
                        height: 48
                        text: "⋯"
                        onClicked: _profileMenu.open()

                        Menu
                        {
                            id: _profileMenu

                            y: parent.height

                            MenuItem
                            {
                                visible: modelData.source.startsWith("http")
                                height: visible ? implicitHeight : 0
                                text: qsTr("Update")
                                onTriggered: Klash.Profiles.updateProfile(modelData.id)
                            }

                            MenuItem
                            {
                                text: qsTr("Remove")
                                onTriggered: _removeDialog.openFor(modelData.id, modelData.name)
                            }
                        }
                    }
                }

                onClicked:
                {
                    if (!Klash.Profiles.activate(modelData.id))
                        root.notifyError(qsTr("Failed to activate %1").arg(modelData.name))
                }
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
            color: Klash.KlashTheme.errorColor
            Layout.fillWidth: true
            wrapMode: Text.WrapAnywhere
            text: Klash.KlashCore.lastError
        }
    }

    // Deletion confirmation (docs/UX.md §3.3): removing a profile deletes
    // the file on disk and cannot be undone
    Dialog
    {
        id: _removeDialog

        property string profileId: ""
        property string profileName: ""
        property bool isActive: profileId.length > 0 && profileId === Klash.Profiles.activeProfile

        function openFor(id, name)
        {
            profileId = id
            profileName = name
            open()
        }

        anchors.centerIn: Overlay.overlay
        width: Math.min(parent ? parent.width - 32 : 360, 360)
        modal: true
        title: qsTr("Remove profile")

        ColumnLayout
        {
            width: parent.width
            spacing: 8

            Label
            {
                Layout.fillWidth: true
                wrapMode: Text.WrapAnywhere
                text: _removeDialog.isActive
                      ? qsTr("Delete %1? It is the active profile and the core will fall back to no configuration.").arg(_removeDialog.profileName)
                      : qsTr("Delete %1? The configuration file will be removed from disk.").arg(_removeDialog.profileName)
            }

            DialogButtonBox
            {
                Button
                {
                    text: qsTr("Cancel")
                    flat: true
                    onClicked: _removeDialog.reject()
                }

                Button
                {
                    text: qsTr("Remove")
                    onClicked:
                    {
                        Klash.Profiles.removeProfile(_removeDialog.profileId)
                        _removeDialog.accept()
                    }
                }
            }
        }
    }
}
