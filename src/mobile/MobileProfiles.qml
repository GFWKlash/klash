/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Controls.impl

import org.maui.klash 1.0 as Klash

Pane
{
    id: control

    leftPadding: 20
    rightPadding: 20
    topPadding: 0

    // "example.com" for subscriptions, the file name for local imports
    function sourceLabel(source)
    {
        if (source.startsWith("http"))
        {
            const match = source.match(/^https?:\/\/([^\/?#]+)/)
            return match ? match[1] : source
        }
        const path = source.startsWith("file:") ? source.substring(5) : source
        const name = path.split("/").pop()
        return name.length > 0 ? name : qsTr("local file")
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
            visible: Klash.Profiles.profiles.length > 0
            topPadding: 8
            opacity: 0.6
            text: qsTr("%n profile(s)", "", Klash.Profiles.profiles.length)
        }

        // No profile: the core runs the built-in config, which sends
        // everything direct - say so instead of a bare "0 profiles"
        EmptyState
        {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: 32
            visible: Klash.Profiles.profiles.length === 0
            title: qsTr("No profiles yet")
            description: qsTr("Paste a subscription URL below to import one. Until then all traffic goes direct.")
        }

        ListView
        {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: Klash.Profiles.profiles.length > 0
            // Active profile first: it is the one people look for
            model: Klash.Profiles.profiles.slice().sort(
                       (a, b) => (b.id === Klash.Profiles.activeProfile) - (a.id === Klash.Profiles.activeProfile))
            clip: true

            delegate: ItemDelegate
            {
                id: _profileDelegate

                required property var modelData
                required property int index

                width: ListView.view ? ListView.view.width : 0

                leftPadding: 0

                rightPadding: 0
                height: 72

                readonly property bool active: modelData.id === Klash.Profiles.activeProfile

                Accessible.name: modelData.name + (active ? ", " + qsTr("active") : "")

                contentItem: RowLayout
                {
                    spacing: 12

                    // Active marker: a check in the accent color, empty
                    // space for the others so names stay aligned
                    Item
                    {
                        Layout.preferredWidth: 20
                        Layout.preferredHeight: 20

                        IconImage
                        {
                            anchors.fill: parent
                            visible: _profileDelegate.active
                            source: "qrc:/org/maui/klash/mobile/icons/check.svg"
                            sourceSize: Qt.size(20, 20)
                            color: Klash.KlashTheme.interactiveColor
                        }
                    }

                    ColumnLayout
                    {
                        Layout.fillWidth: true
                        spacing: 2

                        Label
                        {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            font.weight: _profileDelegate.active ? Font.Bold : Font.Normal
                            color: _profileDelegate.active ? Klash.KlashTheme.interactiveColor
                                                           : palette.windowText
                            text: modelData.name
                        }

                        Label
                        {
                            opacity: 0.6
                            font.pointSize: 10
                            elide: Text.ElideMiddle
                            Layout.fillWidth: true
                            text: control.sourceLabel(modelData.source)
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
            Layout.topMargin: 8
            Layout.bottomMargin: 8
            spacing: 8

            TextField
            {
                id: _urlField
                Layout.fillWidth: true
                Layout.preferredHeight: 44
                placeholderText: qsTr("Subscription URL")
                // URL keyboard: no capitalised "Https", no autocorrect
                inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoAutoUppercase
                                  | Qt.ImhNoPredictiveText
                onAccepted: _importButton.importUrl()
            }

            Button
            {
                id: _importButton

                function importUrl()
                {
                    const url = _urlField.text.trim()
                    if (url.length === 0)
                        return
                    Qt.inputMethod.hide()
                    Klash.Profiles.importFromUrl(url, "")
                    _urlField.clear()
                }

                // Same height as the field so the row reads as one control
                Layout.preferredHeight: 44
                highlighted: true
                enabled: _urlField.text.trim().length > 0
                text: qsTr("Import")
                onClicked: importUrl()
            }
        }

        Label
        {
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
