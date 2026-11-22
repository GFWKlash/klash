/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts

import org.mauikit.controls as Maui
import org.maui.klash 1.0 as Klash
import "../components"

Maui.Page
{
    id: control

    headBar.visible: !root.isWide

    headBar.leftContent: NavMenuButton
    {
        onNavigate: (index) => root.openPage(index)
    }

    headBar.middleContent: RowLayout
    {
        Image
        {
            sourceSize.height: Maui.Style.iconSizes.medium
            sourceSize.width: Maui.Style.iconSizes.medium
            source: "qrc:/assets/logo.png"
        }

        Label
        {
            font.bold: true
            text: i18n("Profiles")
        }
    }

    headBar.rightContent: [
        ToolButton
        {
            icon.name: "list-add"
            text: i18n("Add URL")
            onClicked: _urlPopup.open()
        },

        ToolButton
        {
            icon.name: "document-open"
            text: i18n("Import file")
            onClicked: _fileDialog.open()
        },

        StatusChip {}
    ]

    FileDialog
    {
        id: _fileDialog
        nameFilters: ["Clash configs (*.yaml *.yml)"]
        onAccepted: Klash.Profiles.importFromFile(file.toLocalFile(), "")
    }

    Popup
    {
        id: _urlPopup
        anchors.centerIn: Overlay.overlay
        width: Math.min(parent ? parent.width * 0.8 : 500, 500)
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        ColumnLayout
        {
            width: parent.width
            spacing: Maui.Style.space.medium

            Label
            {
                font.bold: true
                text: i18n("Import subscription")
            }

            TextField
            {
                id: _urlField
                Layout.fillWidth: true
                placeholderText: i18n("https://example.com/subscription")
            }

            TextField
            {
                id: _nameField
                Layout.fillWidth: true
                placeholderText: i18n("Profile name (optional)")
            }

            Label
            {
                Layout.fillWidth: true
                visible: Klash.KlashCore.lastError.length > 0
                color: Klash.KlashTheme.errorColor
                wrapMode: Text.WrapAnywhere
                text: Klash.KlashCore.lastError
            }

            RowLayout
            {
                Layout.alignment: Qt.AlignRight

                Button
                {
                    text: i18n("Cancel")
                    onClicked: _urlPopup.close()
                }

                Button
                {
                    text: i18n("Import")
                    enabled: _urlField.text.length > 0
                    onClicked:
                    {
                        Klash.Profiles.importFromUrl(_urlField.text.trim(), _nameField.text.trim())
                        _urlField.clear()
                        _nameField.clear()
                        _urlPopup.close()
                    }
                }
            }
        }
    }

    // Empty state (docs/UX.md §3.1, §4.3): guide new users to the import CTAs
    EmptyState
    {
        anchors.centerIn: parent
        visible: Klash.Profiles.profiles.length === 0
        title: i18n("No profiles yet")
        description: i18n("Import a subscription URL or a local configuration file. Switching profiles updates the core in place.")
        Button
        {
            text: i18n("Import subscription")
            onClicked: _urlPopup.open()
        }

        Button
        {
            text: i18n("Import file")
            onClicked: _fileDialog.open()
        }
    }

    Maui.ListBrowser
    {
        anchors.fill: parent
        visible: Klash.Profiles.profiles.length > 0

        flickable.header: Column
        {
            width: parent.width
            topPadding: Maui.Style.space.medium

            Label
            {
                x: Maui.Style.space.big
                opacity: 0.7
                text: i18n("%1 profiles").arg(Klash.Profiles.profiles.length)
            }

            Label
            {
                x: Maui.Style.space.big
                visible: Klash.KlashCore.lastError.length > 0
                color: Klash.KlashTheme.errorColor
                width: parent.width - Maui.Style.space.big * 2
                wrapMode: Text.WrapAnywhere
                text: Klash.KlashCore.lastError
            }
        }

        model: Klash.Profiles.profiles

        delegate: Maui.ListBrowserDelegate
        {
            id: _profileDelegate

            required property var modelData

            width: ListView.view.width

            isCurrentItem: modelData.id === Klash.Profiles.activeProfile

            label1.text: modelData.name
                         + (modelData.id === Klash.Profiles.activeProfile ? "  ·  " + i18n("active") : "")
            label2.text: (modelData.source.startsWith("http") ? modelData.source : i18n("local file"))
                         + "  ·  " + i18n("updated %1").arg(new Date(modelData.updated * 1000).toLocaleDateString())

            label3.text: (modelData.total > 0
                          ? Klash.KlashTheme.formatBytes(modelData.download + modelData.upload) + " / " + Klash.KlashTheme.formatBytes(modelData.total)
                          : "")
                         + (modelData.expire > 0
                            ? "  ·  " + i18n("expires %1").arg(new Date(modelData.expire * 1000).toLocaleDateString())
                            : "")
            label3.color: modelData.total > 0 && (modelData.download + modelData.upload) / modelData.total > 0.9
                          ? Klash.KlashTheme.warningColor : Klash.KlashTheme.unknownColor

            onClicked:
            {
                if (!Klash.Profiles.activate(modelData.id))
                    root.notifyError(i18n("Failed to activate %1").arg(modelData.name))
            }
        }
    }

    // Per-profile trailing actions are exposed through the context menu area
    // below the list to keep delegates simple
    footer: Column
    {
        visible: Klash.Profiles.profiles.length > 0
        width: parent ? parent.width : 0
        topPadding: Maui.Style.space.medium
        bottomPadding: Maui.Style.space.big
        spacing: Maui.Style.space.small

        Repeater
        {
            model: Klash.Profiles.profiles

            RowLayout
            {
                required property var modelData

                x: Maui.Style.space.big
                width: parent.width - Maui.Style.space.big * 2

                Item { Layout.fillWidth: true }

                ToolButton
                {
                    visible: modelData.source.startsWith("http")
                    text: i18n("Update")
                    onClicked: Klash.Profiles.updateProfile(modelData.id)
                }

                ToolButton
                {
                    text: i18n("Remove")
                    onClicked: _removeDialog.openFor(modelData.id, modelData.name)
                }
            }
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
        width: Math.min(parent ? parent.width * 0.8 : 440, 440)
        modal: true
        title: i18n("Remove profile")

        ColumnLayout
        {
            width: parent.width
            spacing: Maui.Style.space.medium

            Label
            {
                Layout.fillWidth: true
                wrapMode: Text.WrapAnywhere
                text: _removeDialog.isActive
                      ? i18n("Delete %1? It is the active profile and the core will fall back to no configuration.").arg(_removeDialog.profileName)
                      : i18n("Delete %1? The configuration file will be removed from disk.").arg(_removeDialog.profileName)
            }

            DialogButtonBox
            {
                Button
                {
                    text: i18n("Cancel")
                    onClicked: _removeDialog.reject()
                }

                Button
                {
                    text: i18n("Remove")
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
