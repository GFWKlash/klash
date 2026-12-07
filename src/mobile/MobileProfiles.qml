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
        return secs > 0 ? new Date(secs * 1000).toLocaleDateString(Qt.locale(), Locale.ShortFormat) : ""
    }

    ColumnLayout
    {
        anchors.fill: parent
        spacing: 8

        Label
        {
            visible: Klash.Profiles.profiles.length > 0
            topPadding: 8
            opacity: 0.68
            text: Klash.Profiles.profiles.length === 1 ? qsTr("1 profile")
                  : qsTr("%1 profiles").arg(Klash.Profiles.profiles.length)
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

            delegate: ListRow
            {
                id: _profileDelegate

                required property var modelData
                required property int index

                readonly property bool active: modelData.id === Klash.Profiles.activeProfile
                readonly property real usedRatio: modelData.total > 0
                    ? (modelData.download + modelData.upload) / modelData.total : 0
                readonly property bool expiringSoon: modelData.expire > 0
                    && modelData.expire * 1000 - Date.now() < 7 * 24 * 3600 * 1000

                width: ListView.view ? ListView.view.width : 0
                first: index === 0
                last: index === ListView.view.count - 1
                title: modelData.name
                titleBold: active
                titleColor: active ? palette.accent : palette.windowText
                checkmark: active
                // Keep the ⋯ buttons in one column whichever row is active
                reserveCheckmark: true
                // The expiry date must stay readable, so these lines wrap
                // rather than being cut at the row's end
                wrapText: true
                // Non-breaking spaces keep each label with its value when
                // the line wraps
                subtitle: control.sourceLabel(modelData.source)
                          + "  ·  " + qsTr("updated\u00a0%1").arg(control.formatDate(modelData.updated))
                detail: modelData.total > 0
                        ? qsTr("%1 of %2 used").arg(Klash.KlashTheme.formatBytes(modelData.download + modelData.upload))
                                               .arg(Klash.KlashTheme.formatBytes(modelData.total))
                          + (modelData.expire > 0
                             ? "  ·\u00a0" + qsTr("expires\u00a0%1").arg(control.formatDate(modelData.expire))
                             : "")
                        : ""
                // Only a quota close to its end deserves a warning color
                detailColor: usedRatio >= 0.9 || expiringSoon ? Klash.KlashTheme.warningColor
                                                              : palette.windowText

                Accessible.name: modelData.name + (active ? ", " + qsTr("active") : "")

                // Row-level overflow menu with a 44pt touch target
                ToolButton
                {
                    width: 44
                    height: 44
                    text: "⋯"
                    palette.buttonText: control.palette.accent
                    Accessible.name: qsTr("More actions for %1").arg(_profileDelegate.title)
                    onClicked: _profileMenu.open()

                    Menu
                    {
                        id: _profileMenu

                        // Right-aligned under the button, inside the window
                        x: parent.width - width
                        y: parent.height

                        MenuItem
                        {
                            visible: _profileDelegate.modelData.source.startsWith("http")
                            height: visible ? implicitHeight : 0
                            text: qsTr("Update")
                            onTriggered: Klash.Profiles.updateProfile(_profileDelegate.modelData.id)
                        }

                        MenuItem
                        {
                            text: qsTr("Remove")
                            // Destructive: red, as the system menus show it
                            palette.windowText: Klash.KlashTheme.errorColor
                            palette.text: Klash.KlashTheme.errorColor
                            palette.buttonText: Klash.KlashTheme.errorColor
                            onTriggered: _removeDialog.openFor(_profileDelegate.modelData.id,
                                                               _profileDelegate.modelData.name)
                        }
                    }
                }

                onClicked:
                {
                    // Feedback arrives through the backend's signals ("Switched
                    // to" or the failure); clicking the active row is a no-op
                    Klash.Profiles.activate(modelData.id)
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

            ActionButton
            {
                id: _importButton

                function importUrl()
                {
                    const url = _urlField.text.trim()
                    if (url.length === 0)
                        return
                    Qt.inputMethod.hide()
                    // The field keeps the URL until the import lands: a
                    // failure leaves it there for a retry (the error shows
                    // below; the snackbar repeats it anywhere)
                    Klash.Profiles.importFromUrl(url, "")
                }

                // Same height as the field so the row reads as one control.
                // Follows the field: Material's outlined field won't shrink
                // to 44
                Layout.preferredHeight: _urlField.height
                enabled: _urlField.text.trim().length > 0 && !Klash.Profiles.fetching
                text: Klash.Profiles.fetching ? qsTr("Downloading…") : qsTr("Import")
                onClicked: importUrl()
            }
        }

        Label
        {
            visible: Klash.Profiles.lastError.length > 0
            color: Klash.KlashTheme.errorColor
            Layout.fillWidth: true
            wrapMode: Text.WrapAnywhere
            text: Klash.Profiles.lastError
        }
    }

    // The field clears when the import has landed, not when the tap happens
    Connections
    {
        target: Klash.Profiles

        function onProfileImported(id)
        {
            _urlField.clear()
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
        onAccepted: Klash.Profiles.removeProfile(profileId)

        // Wrap at words: WrapAnywhere split "and" into "an / d"
        Label
        {
            // From the fixed dialog width, not availableWidth (a binding loop
            // through the style's implicit size)
            width: _removeDialog.width - _removeDialog.leftPadding - _removeDialog.rightPadding
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            text: _removeDialog.isActive
                  ? qsTr("Delete %1? It is the active profile and the core will fall back to no configuration.").arg(_removeDialog.profileName)
                  : qsTr("Delete %1? The configuration file will be removed from disk.").arg(_removeDialog.profileName)
        }

        // The dialog's own footer, so the style lays the buttons out as an
        // alert: two equal text buttons, the destructive one in red
        footer: DialogButtonBox
        {
            Button
            {
                flat: true
                text: qsTr("Cancel")
                DialogButtonBox.buttonRole: DialogButtonBox.RejectRole
            }

            // AcceptRole puts it after Cancel (Cancel leads, as on iOS);
            // the style ignores palette colors here, so the label is
            // drawn red directly
            Button
            {
                id: _removeButton
                flat: true
                text: qsTr("Remove")
                DialogButtonBox.buttonRole: DialogButtonBox.AcceptRole
                contentItem: Label
                {
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    font.pointSize: _removeButton.font.pointSize
                    font.weight: Font.DemiBold
                    color: Klash.KlashTheme.errorColor
                    text: _removeButton.text
                }
            }
        }
    }
}
