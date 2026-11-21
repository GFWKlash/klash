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

Maui.Page
{
    id: control

    headBar.visible: !root.isWide

    headBar.leftContent: Maui.ToolButtonMenu
    {
        icon.name: "application-menu"

        MenuItem { text: i18n("Home"); icon.name: "home"; onTriggered: root.openPage(0) }
        MenuItem { text: i18n("Proxies"); icon.name: "network-server"; onTriggered: root.openPage(1) }
        MenuItem { text: i18n("Profiles"); icon.name: "document-import"; onTriggered: root.openPage(2) }
        MenuItem { text: i18n("Data"); icon.name: "dashboard-show"; onTriggered: root.openPage(3) }
        MenuItem { text: i18n("Settings"); icon.name: "settings-configure"; onTriggered: root.openPage(4) }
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
        }
    ]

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
                color: "#f44336"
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

    Maui.ListBrowser
    {
        anchors.fill: parent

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
                color: "#f44336"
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
                          ? formatBytes(modelData.download + modelData.upload) + " / " + formatBytes(modelData.total)
                          : "")
                         + (modelData.expire > 0
                            ? "  ·  " + i18n("expires %1").arg(new Date(modelData.expire * 1000).toLocaleDateString())
                            : "")
            label3.color: modelData.total > 0 && (modelData.download + modelData.upload) / modelData.total > 0.9 ? "#ff9800" : "#9e9e9e"

            onClicked:
            {
                if (!Klash.Profiles.activate(modelData.id))
                    console.log("profile activation failed")
            }
        }
    }

    // Per-profile trailing actions are exposed through the context menu area
    // below the list to keep delegates simple
    footer: Column
    {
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
                    onClicked: Klash.Profiles.removeProfile(modelData.id)
                }
            }
        }
    }
}
