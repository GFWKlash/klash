/*
 * Copyright 2021 GFWK <gofuwako@gmail.com>
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.mauikit.controls as Maui
import org.maui.klash 1.0 as Klash
import "../components"

Maui.Page
{
    id: control

    // Keyboard hooks (docs/UX.md §3.6), driven by the main window shortcuts
    function refresh()
    {
        Klash.Profiles.reload()
    }


    headBar.leftContent: NarrowNavMenu {}

    headBar.middleContent: PageTitle
    {
        text: i18n("Profiles")
    }

    // Icon only where the labels would not fit next to the title and the
    // status chip
    headBar.rightContent: [
        ToolButton
        {
            icon.name: "list-add"
            text: i18n("Add URL")
            display: control.width < Kirigami.Units.gridUnit * 24 ? AbstractButton.IconOnly : AbstractButton.TextBesideIcon
            enabled: !Klash.Profiles.fetching
            ToolTip.visible: hovered
            ToolTip.delay: Maui.Style.units.toolTipDelay
            ToolTip.text: text
            onClicked: _urlPopup.open()
        },

        ToolButton
        {
            icon.name: "document-open"
            text: i18n("Import file")
            display: control.width < Kirigami.Units.gridUnit * 24 ? AbstractButton.IconOnly : AbstractButton.TextBesideIcon
            enabled: !Klash.Profiles.fetching
            ToolTip.visible: hovered
            ToolTip.delay: Maui.Style.units.toolTipDelay
            ToolTip.text: text
            onClicked: _fileDialog.open()
        },

        StatusChip {}
    ]

    FileDialog
    {
        id: _fileDialog
        nameFilters: ["Clash configs (*.yaml *.yml)"]
        // selectedFile, not file: Qt 6's FileDialog has no property of the
        // latter name, and the lookup threw into nowhere
        onAccepted: Klash.Profiles.importFromFile(selectedFile.toLocalFile(), "")
    }

    Popup
    {
        id: _urlPopup
        anchors.centerIn: Overlay.overlay
        width: Math.min(parent ? parent.width * 0.8 : 500, 500)
        // A download in flight must not be dismissed into nowhere: its
        // outcome lands on this popup's error label or closes it
        closePolicy: Klash.Profiles.fetching ? Popup.NoAutoClose
                                             : Popup.CloseOnEscape | Popup.CloseOnPressOutside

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
                visible: Klash.Profiles.lastError.length > 0
                color: Klash.KlashTheme.errorColor
                wrapMode: Text.WrapAnywhere
                text: Klash.Profiles.lastError
            }

            RowLayout
            {
                Layout.alignment: Qt.AlignRight

                Button
                {
                    text: i18n("Cancel")
                    enabled: !Klash.Profiles.fetching
                    onClicked: _urlPopup.close()
                }

                Button
                {
                    // The popup stays up until the outcome is in: a failure
                    // keeps the URL for a retry instead of asking the user
                    // to retype a token-bearing link
                    text: Klash.Profiles.fetching ? i18n("Downloading…") : i18n("Import")
                    enabled: _urlField.text.length > 0 && !Klash.Profiles.fetching
                    onClicked: Klash.Profiles.importFromUrl(_urlField.text.trim(), _nameField.text.trim())
                }
            }
        }
    }

    // Close the import popup only when the import has landed; an error
    // leaves it open with the reason in the label above
    Connections
    {
        target: Klash.Profiles

        function onProfileImported(id)
        {
            _urlField.clear()
            _nameField.clear()
            _urlPopup.close()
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
        // Rows scrolled out of the list must not be painted over the head
        // bar: the browser does not clip by default
        clip: true

        flickable.header: Column
        {
            width: parent.width
            topPadding: Maui.Style.space.medium

            Label
            {
                x: Maui.Style.space.big
                opacity: 0.7
                text: i18np("%1 profile", "%1 profiles", Klash.Profiles.profiles.length)
            }

            Label
            {
                x: Maui.Style.space.big
                visible: Klash.Profiles.lastError.length > 0
                color: Klash.KlashTheme.errorColor
                width: parent.width - Maui.Style.space.big * 2
                wrapMode: Text.WrapAnywhere
                text: Klash.Profiles.lastError
            }
        }

        model: Klash.Profiles.profiles

        delegate: Maui.ListBrowserDelegate
        {
            id: _profileDelegate

            required property var modelData

            width: ListView.view.width

            isCurrentItem: modelData.id === Klash.Profiles.activeProfile

            // Only the host of a subscription: the full URL carries its
            // token, which has no place on screen (in a shared window or a
            // screenshot no less than on the list itself)
            readonly property string sourceLabel: modelData.source.startsWith("http")
                                                 ? modelData.source.replace(/^https?:\/\/([^\/?#]+).*$/, "$1")
                                                 : i18n("local file")

            label1.text: modelData.name
                         + (modelData.id === Klash.Profiles.activeProfile ? "  ·  " + i18n("active") : "")
            label2.text: _profileDelegate.sourceLabel
                         + "  ·  " + i18n("updated %1").arg(new Date(modelData.updated * 1000).toLocaleDateString())

            label3.text: (modelData.total > 0
                          ? Klash.KlashTheme.formatBytes(modelData.download + modelData.upload) + " / " + Klash.KlashTheme.formatBytes(modelData.total)
                          : "")
                         + (modelData.expire > 0
                            ? "  ·  " + i18n("expires %1").arg(new Date(modelData.expire * 1000).toLocaleDateString())
                            : "")
            // The status colors are picked to sit on the page, not on the
            // selection: there the line takes the row's own text color
            label3.color: _profileDelegate.isCurrentItem ? control.Maui.Theme.highlightedTextColor
                          : (modelData.total > 0 && (modelData.download + modelData.upload) / modelData.total > 0.9
                             ? Klash.KlashTheme.warningColor : Klash.KlashTheme.unknownColor)

            onClicked:
            {
                // Feedback arrives through the backend's signals: the
                // snackbar reports "Switched to" or the failure (the
                // activation reloads off the GUI thread, so activate is
                // async and returns nothing). Clicking the active row is
                // a no-op by design.
                Klash.Profiles.activate(modelData.id)
            }

            // Actions sit on their own row so it's clear which profile
            // they act on
            RowAction
            {
                visible: _profileDelegate.modelData.source.startsWith("http")
                text: i18n("Update")
                enabled: !Klash.Profiles.fetching
                onClicked: Klash.Profiles.updateProfile(_profileDelegate.modelData.id)
            }

            RowAction
            {
                text: i18n("Remove")
                onClicked: _removeDialog.openFor(_profileDelegate.modelData.id,
                                                 _profileDelegate.modelData.name)
            }
        }
    }

    // A text action on a profile row. The style colors a button from the
    // palette of buttons, which stays dark on the highlighted row, so the
    // label takes the colors of its row instead. Under a hovering pointer
    // the style paints a light background, which would take the white
    // label with it on the selected row: hovered, the label is back to the
    // ordinary text color, as on any other row.
    component RowAction : ToolButton
    {
        id: _action

        readonly property color ink: _action.pressed || _action.down ? _action.Maui.Theme.highlightedTextColor
                               : _action.hovered ? _action.Maui.Theme.textColor
                               : _profileDelegate.isCurrentItem ? _profileDelegate.Maui.Theme.highlightedTextColor
                                                                : _action.Maui.Theme.textColor

        contentItem: Label
        {
            text: _action.text
            color: _action.ink
        }
    }

    // Deletion confirmation (docs/UX.md §3.3): removing a profile deletes
    // the file on disk and cannot be undone
    ConfirmDialog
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

        title: i18n("Remove profile")
        text: isActive
              ? i18n("Delete %1? It is the active profile and the core will fall back to no configuration.").arg(profileName)
              : i18n("Delete %1? The configuration file will be removed from disk.").arg(profileName)
        actionText: i18n("Remove")

        onConfirmed: Klash.Profiles.removeProfile(profileId)
    }
}
