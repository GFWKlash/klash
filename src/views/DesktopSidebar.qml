// Copyright 2018-2020 Camilo Higuita <milo.h@aol.com>
// Copyright 2018-2020 Nitrux Latinoamericana S.C.
//
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.mauikit.controls as Maui
import org.maui.klash 1.0 as Klash

// Desktop navigation sidebar (docs/UX.md §2.3): compact icon+label rows
// driven by the Nav page registry. The current page is marked by highlight
// background, bold label and an emblem - not by color alone.
Item
{
    id: control

    anchors.fill: parent

    // Room left above the rows, for the window buttons that sit on the
    // sidebar's top where the window has no title bar of its own (macOS)
    property int topInset: 0

    signal itemSelected(int index)

    ListView
    {
        id: _pagesList

        anchors.fill: parent
        anchors.margins: Maui.Style.space.small
        anchors.topMargin: control.topInset + Maui.Style.space.medium
        anchors.bottomMargin: Maui.Style.space.medium

        spacing: Maui.Style.space.tiny
        interactive: false
        model: Klash.Nav.pages
        currentIndex: Klash.Nav.currentPageIndex

        delegate: ItemDelegate
        {
            id: _pageRow

            required property var model
            required property int index

            readonly property bool isCurrent: index === Klash.Nav.currentPageIndex

            width: ListView.view.width
            height: Maui.Style.iconSizes.medium + Maui.Style.space.medium
            hoverEnabled: true

            background: Rectangle
            {
                radius: Maui.Style.radiusV
                color: _pageRow.isCurrent ? control.Maui.Theme.highlightColor
                        : (_pageRow.hovered ? control.Maui.Theme.hoverColor : "transparent")
            }

            contentItem: RowLayout
            {
                spacing: Maui.Style.space.medium

                Kirigami.Icon
                {
                    Layout.leftMargin: Maui.Style.space.small
                    Layout.preferredWidth: Maui.Style.iconSizes.medium
                    Layout.preferredHeight: Maui.Style.iconSizes.medium
                    isMask: true
                    source: _pageRow.model.icon
                    color: _pageRow.isCurrent ? control.Maui.Theme.highlightedTextColor
                                             : control.Maui.Theme.textColor
                }

                Label
                {
                    Layout.fillWidth: true
                    text: i18n(_pageRow.model.name)
                    font.bold: _pageRow.isCurrent
                    color: _pageRow.isCurrent ? control.Maui.Theme.highlightedTextColor
                                             : control.Maui.Theme.textColor
                    elide: Text.ElideRight
                }

                Kirigami.Icon
                {
                    Layout.rightMargin: Maui.Style.space.small
                    visible: _pageRow.isCurrent
                    Layout.preferredWidth: Maui.Style.iconSizes.small
                    Layout.preferredHeight: Maui.Style.iconSizes.small
                    isMask: true
                    source: "emblem-default"
                    color: control.Maui.Theme.highlightedTextColor
                }
            }

            onClicked: control.itemSelected(_pageRow.index)
        }
    }
}
